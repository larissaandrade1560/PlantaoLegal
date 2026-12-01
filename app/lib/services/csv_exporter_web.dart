import 'dart:js_interop';
import 'dart:js_interop_unsafe';

Future<void> exportCsvFile({
  required String csvContent,
  required String filename,
}) async {
  final blobCtor = globalContext['Blob'] as JSFunction;
  final parts = <JSAny>[csvContent.toJS].toJS;
  final options = JSObject()..['type'] = 'text/csv;charset=utf-8'.toJS;
  final blob = blobCtor.callAsConstructor<JSObject>(parts, options);

  final urlApi = globalContext['URL'] as JSObject;
  final objectUrl = urlApi.callMethod<JSString>('createObjectURL'.toJS, blob);

  final document = globalContext['document'] as JSObject;
  final anchor = document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
  anchor['href'] = objectUrl;
  anchor['download'] = filename.toJS;

  final body = document['body'] as JSObject?;
  body?.callMethod<JSAny?>('appendChild'.toJS, anchor);
  anchor.callMethod<JSAny?>('click'.toJS);
  body?.callMethod<JSAny?>('removeChild'.toJS, anchor);
  urlApi.callMethod<JSAny?>('revokeObjectURL'.toJS, objectUrl);
}
