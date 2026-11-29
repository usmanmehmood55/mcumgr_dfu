import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('window.onbeforeunload')
external set _onBeforeUnload(JSFunction? handler);

/// Asks before the browser tab closes or reloads.
void guardLeaving(bool guard) => _onBeforeUnload = guard ? _ask.toJS : null;

void _ask(JSObject event) => event.callMethod<JSAny?>('preventDefault'.toJS);
