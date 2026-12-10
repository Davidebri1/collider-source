import 'package:dart_agent_core/dart_agent_core.dart';

/// Web stand-in for the native JavaScript runtime. Skill files are visible
/// about their absence: execution returns a real failed result naming the
/// platform limitation, so the agent surfaces it instead of hanging.
class FlutterJavaScriptRuntime implements JavaScriptRuntime {
  static const String unavailableMessage =
      'JavaScript Skills run on the phone build (QuickJS / JavaScriptCore are '
      'native engines); this surface cannot execute them here.';

  const FlutterJavaScriptRuntime();

  @override
  Future<JavaScriptExecutionResult> executeFile({
    required String scriptPath,
    Map<String, dynamic>? args,
    Duration? timeout,
    required JavaScriptBridgeRegistry bridgeRegistry,
    required JavaScriptBridgeContext bridgeContext,
  }) async {
    return JavaScriptExecutionResult(
      success: false,
      error: unavailableMessage,
    );
  }
}
