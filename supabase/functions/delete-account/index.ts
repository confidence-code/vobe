// Supabase Edge Function: delete-account
//
// Permanently deletes the calling user's account: their data across every
// known table, then the Supabase Auth user itself. Deleting the auth user
// requires the SERVICE_ROLE key (never exposed to the client) — that's
// why this has to run server-side rather than directly from the app.
//
// Deploy with:
//   supabase functions deploy delete-account
//
// Requires these secrets (SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are
// auto-provided by Supabase to every edge function — no manual setup
// needed for those two):
//   supabase secrets set SUPABASE_SERVICE_ROLE_KEY=...   (usually automatic)
//
// The client calls this via supabase.functions.invoke('delete-account'),
// which forwards the user's auth token — we use that token to identify
// *whose* account to delete (never trust a client-supplied user id).

import { serve } from 'https://deno.land/std@0.208.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

// Every table that stores rows tied to a user, and the column that points
// at them. Deleted in order before the profile row itself, then the auth
// user. Wrapped individually in try/catch below so a renamed/missing
// table doesn't abort the whole deletion — this list reflects every
// table referenced across Vobe's build so far; add to it if you add new
// user-owned tables later.
const USER_OWNED_TABLES: { table: string; column: string }[] = [
  { table: 'likes', column: 'user_id' },
  { table: 'comment_likes', column: 'user_id' },
  { table: 'comments', column: 'user_id' },
  { table: 'shares', column: 'user_id' },
  { table: 'saved_posts', column: 'user_id' },
  { table: 'posts', column: 'user_id' },
  { table: 'story_comments', column: 'user_id' },
  { table: 'story_poll_votes', column: 'voter_id' },
  { table: 'stories', column: 'user_id' },
  { table: 'messages', column: 'sender_id' },
  { table: 'messages', column: 'recipient_id' },
  { table: 'conversation_clears', column: 'user_id' },
  { table: 'muted_conversations', column: 'user_id' },
  { table: 'visibility_exceptions', column: 'owner_id' },
  { table: 'visibility_exceptions', column: 'target_user_id' },
  { table: 'group_members', column: 'user_id' },
  { table: 'notifications', column: 'recipient_id' },
  { table: 'notifications', column: 'actor_id' },
  { table: 'follows', column: 'follower_id' },
  { table: 'follows', column: 'following_id' },
];

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'Missing Authorization header' }), {
        status: 401,
        headers: { ...corsHeaders, 'content-type': 'application/json' },
      });
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

    // Client scoped to the caller's own token — used only to verify who
    // they are, never to perform the deletion itself.
    const callerClient = createClient(supabaseUrl, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userError } = await callerClient.auth.getUser();
    if (userError || !userData.user) {
      return new Response(JSON.stringify({ error: 'Could not verify caller identity' }), {
        status: 401,
        headers: { ...corsHeaders, 'content-type': 'application/json' },
      });
    }
    const userId = userData.user.id;

    // Admin client — the only one allowed to actually delete rows/the user.
    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    const failures: string[] = [];
    for (const { table, column } of USER_OWNED_TABLES) {
      const { error } = await adminClient.from(table).delete().eq(column, userId);
      if (error) failures.push(`${table}.${column}: ${error.message}`);
    }

    // Profile row last (other tables may reference it), then the actual
    // login account.
    const { error: profileError } = await adminClient.from('profiles').delete().eq('id', userId);
    if (profileError) failures.push(`profiles: ${profileError.message}`);

    const { error: authDeleteError } = await adminClient.auth.admin.deleteUser(userId);
    if (authDeleteError) {
      return new Response(
        JSON.stringify({
          error: `Data was cleared but the account itself could not be deleted: ${authDeleteError.message}`,
          partialFailures: failures,
        }),
        { status: 500, headers: { ...corsHeaders, 'content-type': 'application/json' } },
      );
    }

    return new Response(JSON.stringify({ success: true, partialFailures: failures }), {
      headers: { ...corsHeaders, 'content-type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e) }), {
      status: 500,
      headers: { ...corsHeaders, 'content-type': 'application/json' },
    });
  }
});
