import 'dart:typed_data';

/// Wraps raw 16-bit PCM audio bytes in a WAV header so the result is a
/// standard playable audio file. Using this instead of writing to a temp
/// file means voice-note recording needs zero platform-specific file I/O,
/// so the exact same code path works on Flutter Web, iOS, and Android.
Uint8List pcmToWav(
  List<int> pcmBytes, {
  int sampleRate = 16000,
  int numChannels = 1,
  int bitsPerSample = 16,
}) {
  final dataLength = pcmBytes.length;
  final byteRate = sampleRate * numChannels * bitsPerSample ~/ 8;
  final blockAlign = numChannels * bitsPerSample ~/ 8;
  final header = BytesBuilder();

  void writeString(String s) => header.add(s.codeUnits);
  void writeUint32(int v) => header.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff]);
  void writeUint16(int v) => header.add([v & 0xff, (v >> 8) & 0xff]);

  writeString('RIFF');
  writeUint32(36 + dataLength);
  writeString('WAVE');
  writeString('fmt ');
  writeUint32(16); // PCM chunk size
  writeUint16(1); // audio format = PCM
  writeUint16(numChannels);
  writeUint32(sampleRate);
  writeUint32(byteRate);
  writeUint16(blockAlign);
  writeUint16(bitsPerSample);
  writeString('data');
  writeUint32(dataLength);

  final builder = BytesBuilder();
  builder.add(header.toBytes());
  builder.add(pcmBytes);
  return builder.toBytes();
}
