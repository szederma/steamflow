// lib/services/tone_configuration_service.dart
//
// DEPRECATED: This file is kept for backward compatibility.
// Use ToneRangeService instead for all new code.
//
// This file re-exports ToneRangeService as ToneConfigurationService
// so existing code continues to work.
//

import 'tone_range_service.dart';

/// @deprecated Use [ToneRangeService] instead.
/// 
/// This class is a backward-compatible alias for [ToneRangeService].
/// All existing code using ToneConfigurationService will continue to work,
/// but new code should use ToneRangeService directly.
typedef ToneConfigurationService = ToneRangeService;
