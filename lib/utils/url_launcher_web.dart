// lib/utils/url_launcher_web.dart
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

void openUrlWeb(String url) {
  html.window.open(url, '_blank');
}
