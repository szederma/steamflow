// lib/services/data_export_service.dart
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Service for GDPR-compliant data export
/// Uses Cloud Functions to securely export all user data
class DataExportService {
  static final DataExportService _instance = DataExportService._internal();
  factory DataExportService() => _instance;
  DataExportService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  /// Export all user data (GDPR data portability)
  /// Returns a JSON map with all user data
  Future<Map<String, dynamic>> exportUserData() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw DataExportException('Must be logged in to export data');
    }

    try {
      final callable = _functions.httpsCallable('exportUserData');
      final result = await callable.call<Map<String, dynamic>>({});

      return result.data;
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Data export error: ${e.code} - ${e.message}');
      throw DataExportException(e.message ?? 'Failed to export data');
    } catch (e) {
      debugPrint('Data export error: $e');
      throw DataExportException('Failed to export data');
    }
  }

  /// Export data as formatted JSON string (for download/sharing)
  Future<String> exportUserDataAsJson() async {
    final data = await exportUserData();
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(data);
  }
}

/// Exception for data export errors
class DataExportException implements Exception {
  final String message;
  DataExportException(this.message);

  @override
  String toString() => message;
}
