// Web: show browser "Leave site?" when user refreshes or closes tab and there are unsaved changes.
// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;

html.EventListener? _listener;
bool Function()? _getHasUnsaved;

void setBeforeUnloadGuard(bool Function()? getHasUnsaved) {
  if (_listener != null) {
    html.window.removeEventListener('beforeunload', _listener!);
    _listener = null;
  }
  _getHasUnsaved = getHasUnsaved;
  if (getHasUnsaved != null) {
    _listener = (html.Event event) {
      if (_getHasUnsaved?.call() == true) {
        event.preventDefault();
        (event as dynamic).returnValue = '';
      }
    };
    html.window.addEventListener('beforeunload', _listener!);
  }
}
