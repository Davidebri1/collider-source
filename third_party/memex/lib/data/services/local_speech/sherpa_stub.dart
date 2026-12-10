// Web stand-in for the sherpa-onnx local speech engine (phone-only, dart:ffi).
//
// Shape matches only what the three call sites (WhisperService,
// StreamingTranscriber, transcription_isolate) use. Config classes are inert
// data holders; engine classes throw a visible UnsupportedError the moment
// they would touch the native library, so callers surface a real message
// instead of a broken build.

import 'dart:typed_data';

void initBindings() {}

class VadModelConfig {
  final SileroVadModelConfig? sileroVad;
  final int sampleRate;
  final int numThreads;
  final bool debug;
  VadModelConfig({
    this.sileroVad,
    this.sampleRate = 16000,
    this.numThreads = 1,
    this.debug = false,
  });
}

class SileroVadModelConfig {
  final String model;
  final double threshold;
  final double minSilenceDuration;
  final double minSpeechDuration;
  final int windowSize;
  final double maxSpeechDuration;
  SileroVadModelConfig({
    required this.model,
    this.threshold = 0.5,
    this.minSilenceDuration = 0.5,
    this.minSpeechDuration = 0.25,
    this.windowSize = 512,
    this.maxSpeechDuration = 5.0,
  });
}

class SpeechSegment {
  final Float32List samples;
  SpeechSegment(this.samples);
}

Never _unsupported() => throw UnsupportedError(
    'Local speech (sherpa-onnx) is phone-only. On web, cloud transcription serves speech.');

class VoiceActivityDetector {
  VoiceActivityDetector({
    required VadModelConfig config,
    required double bufferSizeInSeconds,
  }) {
    _unsupported();
  }
  void acceptWaveform(List<double> samples) => _unsupported();
  bool isEmpty() => _unsupported();
  SpeechSegment front() => _unsupported();
  void pop() => _unsupported();
  void reset() => _unsupported();
  void free() {}
}

class OfflineWhisperModelConfig {
  final String encoder;
  final String decoder;
  final String language;
  final String task;
  OfflineWhisperModelConfig({
    required this.encoder,
    required this.decoder,
    required this.language,
    required this.task,
  });
}

class OfflineSenseVoiceModelConfig {
  final String model;
  final String language;
  final bool useInverseTextNormalization;
  OfflineSenseVoiceModelConfig({
    required this.model,
    required this.language,
    required this.useInverseTextNormalization,
  });
}

class OfflineModelConfig {
  final OfflineWhisperModelConfig? whisper;
  final OfflineSenseVoiceModelConfig? senseVoice;
  final String tokens;
  final int numThreads;
  final bool debug;
  final String provider;
  final String? modelType;
  OfflineModelConfig({
    this.whisper,
    this.senseVoice,
    required this.tokens,
    this.numThreads = 2,
    this.debug = false,
    required this.provider,
    this.modelType,
  });
}

class OfflineRecognizerConfig {
  final OfflineModelConfig model;
  OfflineRecognizerConfig({required this.model});
}

class OfflineRecognizerResult {
  final String text;
  final String emotion;
  final String event;
  final String lang;
  OfflineRecognizerResult({
    this.text = '',
    this.emotion = '',
    this.event = '',
    this.lang = '',
  });
}

class OfflineStream {
  void acceptWaveform({required List<double> samples, required int sampleRate}) =>
      _unsupported();
  void free() {}
}

class OfflineRecognizer {
  OfflineRecognizer(OfflineRecognizerConfig config) {
    _unsupported();
  }
  OfflineStream createStream() => _unsupported();
  void decode(OfflineStream stream) => _unsupported();
  OfflineRecognizerResult getResult(OfflineStream stream) => _unsupported();
  void free() {}
}

class WaveData {
  final Float32List samples;
  WaveData(this.samples);
}

WaveData readWave(String path) => _unsupported();
