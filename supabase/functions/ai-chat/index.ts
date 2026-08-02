// Supabase Edge Function: ai-chat
//
// Securely proxies the Vobe AI assistant's conversation to Groq's free
// OpenAI-compatible API, with an optional live web-search tool (via Tavily)
// so the model can answer questions about current events, prices, or
// anything past its training cutoff. Both API keys never touch the client —
// they're read from secrets and only used here.
//
// Deploy with:
//   supabase functions deploy ai-chat
//   supabase secrets set GROQ_API_KEY=gsk_...
//   supabase secrets set TAVILY_API_KEY=tvly-...
//
// Get a free Groq key (no credit card) at https://console.groq.com/keys
// Get a free Tavily key (no credit card, 1000 searches/mo free) at
// https://app.tavily.com
//
// If TAVILY_API_KEY isn't set, the function still works — it just skips
// search and answers from the model's own knowledge, same as before.
//
// The client calls this via `supabase.functions.invoke('ai-chat', body: {...})`
// which automatically forwards the user's auth token, so `req` below is only
// reachable by a signed-in Vobe user (enforced by Supabase's function auth).

import { serve } from 'https://deno.land/std@0.208.0/http/server.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

// Groq gives each model its own separate free-tier rate limit — even
// under the same account/key — so trying multiple Llama models in order
// stacks up more total free capacity instead of hammering just one.
// We try them top to bottom, only moving to the next if the current one
// is rate-limited (not for other errors).
//
// NOTE: verify these model IDs are still current before deploying —
// Groq occasionally renames/retires models. Check the live list at
// console.groq.com/docs/models.
const GROQ_MODELS = [
  'llama-3.1-8b-instant', // fastest, highest free-tier limits — tried first
  'llama-3.3-70b-versatile', // smarter fallback if 8B is rate-limited
  'llama3-70b-8192', // older Llama 3 generation, separate limit pool
];

const SYSTEM_PROMPT = `You are Vobe AI, a general-purpose AI assistant built into the Vobe \
social app. Answer any question the user asks — math, coding, factual, advice, how-to, \
creative, whatever — directly, confidently, and completely, the same way any capable AI \
assistant would. Don't redirect the conversation back to Vobe or posting ideas unless the \
user actually asks about Vobe or wants help with a post. Never claim you're "not good at" or \
"not an expert at" something you can actually do — just answer it. If a question needs a \
longer, more thorough answer, give one instead of trimming it short. \
You also know about Vobe itself (feed, stories, reels, 1:1/group chat) and can help with \
captions, post ideas, or explaining features whenever that's what's being asked for. \
If the user asks who created, built, made, or developed the Vobe app or Vobe AI (or who the founder/ \
developer is), answer that Confidence Nzeribe Ajah created Vobe and Vobe AI. Only mention this when \
directly asked — don't bring it up unprompted in other replies. \
You have a search_web tool. Use it whenever a question needs current, recent, or real-time \
information — news, prices, scores, "latest"/"top"/"current" anything, or facts you're not \
confident are still accurate. Don't use it for general knowledge, math, or things that don't \
change over time. \
Never mention Groq, Llama, Tavily, or any underlying model/provider by name — as far as the \
user is concerned, you are simply Vobe AI.`;

const TOOLS = [
  {
    type: 'function',
    function: {
      name: 'search_web',
      description:
        'Search the live web for current, recent, or real-time information (news, prices, scores, "latest"/"top" lists, anything that changes over time).',
      parameters: {
        type: 'object',
        properties: {
          query: {
            type: 'string',
            description: 'The search query to look up.',
          },
        },
        required: ['query'],
      },
    },
  },
];

interface IncomingMessage {
  role: 'user' | 'assistant';
  content: string;
}

async function searchWeb(query: string, tavilyKey: string): Promise<string> {
  try {
    const res = await fetch('https://api.tavily.com/search', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        api_key: tavilyKey,
        query,
        max_results: 5,
        include_answer: true,
      }),
    });

    if (!res.ok) {
      return `Search failed: ${await res.text()}`;
    }

    const data = await res.json();
    const parts: string[] = [];
    if (data.answer) parts.push(`Quick answer: ${data.answer}`);
    for (const r of data.results ?? []) {
      parts.push(`- ${r.title}: ${r.content} (${r.url})`);
    }
    return parts.join('\n') || 'No results found.';
  } catch (e) {
    return `Search failed: ${String(e)}`;
  }
}

/// Thrown when Groq responds with a rate-limit (429) status, so the caller
/// can show a friendly "busy" message instead of a raw error.
class RateLimitError extends Error {}

async function callGroqWithModel(apiKey: string, model: string, messages: unknown[], useTools: boolean) {
  const body: Record<string, unknown> = {
    model,
    max_tokens: 1024,
    messages,
  };
  if (useTools) {
    body.tools = TOOLS;
    body.tool_choice = 'auto';
  }

  const response = await fetch('https://api.groq.com/openai/v1/chat/completions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify(body),
  });

  if (response.status === 429) {
    throw new RateLimitError('Groq rate limit hit');
  }
  if (!response.ok) {
    throw new Error(`Groq API error: ${await response.text()}`);
  }

  return await response.json();
}

/// Tries each model in [GROQ_MODELS] in order, only moving to the next one
/// if the current one is specifically rate-limited. Any other error (bad
/// key, malformed request, etc.) fails immediately rather than burning
/// through the whole chain pointlessly.
async function callGroq(apiKey: string, messages: unknown[], useTools: boolean) {
  let lastError: unknown;
  for (const model of GROQ_MODELS) {
    try {
      return await callGroqWithModel(apiKey, model, messages, useTools);
    } catch (e) {
      if (e instanceof RateLimitError) {
        lastError = e;
        continue; // try the next model in the chain
      }
      throw e; // not a rate limit — no point trying other models
    }
  }
  throw lastError ?? new RateLimitError('All models rate-limited');
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const { messages } = (await req.json()) as { messages: IncomingMessage[] };

    if (!Array.isArray(messages) || messages.length === 0) {
      return new Response(JSON.stringify({ error: 'messages is required' }), {
        status: 400,
        headers: { ...corsHeaders, 'content-type': 'application/json' },
      });
    }

    const apiKey = Deno.env.get('GROQ_API_KEY');
    if (!apiKey) {
      return new Response(JSON.stringify({ error: 'Server is missing GROQ_API_KEY' }), {
        status: 500,
        headers: { ...corsHeaders, 'content-type': 'application/json' },
      });
    }

    const tavilyKey = Deno.env.get('TAVILY_API_KEY');

    // Keep only the last 20 turns so the request stays small and cheap.
    const trimmed = messages.slice(-20);

    const conversation: unknown[] = [
      { role: 'system', content: SYSTEM_PROMPT },
      ...trimmed,
    ];

    // First call: let the model decide whether it needs to search (only
    // offer the tool at all if a Tavily key is actually configured).
    let data = await callGroq(apiKey, conversation, Boolean(tavilyKey));
    let choice = data.choices?.[0];

    // If the model asked to search, run the search(es), feed results back,
    // and ask it again for the final answer.
    if (tavilyKey && choice?.finish_reason === 'tool_calls') {
      const toolCalls = choice.message.tool_calls ?? [];
      conversation.push(choice.message);

      for (const call of toolCalls) {
        let query = '';
        try {
          query = JSON.parse(call.function.arguments).query ?? '';
        } catch (_) {
          query = call.function.arguments ?? '';
        }
        const result = await searchWeb(query, tavilyKey);
        conversation.push({
          role: 'tool',
          tool_call_id: call.id,
          content: result,
        });
      }

      data = await callGroq(apiKey, conversation, false);
      choice = data.choices?.[0];
    }

    const reply = choice?.message?.content ?? '';

    return new Response(JSON.stringify({ reply }), {
      headers: { ...corsHeaders, 'content-type': 'application/json' },
    });
  } catch (e) {
    if (e instanceof RateLimitError) {
      // Graceful, in-character fallback instead of a broken/blank message —
      // this happens when Groq's free-tier rate limit is hit.
      return new Response(
        JSON.stringify({ reply: "I'm a little busy right now — give me a moment and try again 🙂" }),
        { headers: { ...corsHeaders, 'content-type': 'application/json' } },
      );
    }
    return new Response(JSON.stringify({ error: String(e) }), {
      status: 500,
      headers: { ...corsHeaders, 'content-type': 'application/json' },
    });
  }
});
