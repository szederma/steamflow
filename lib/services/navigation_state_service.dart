// lib/services/navigation_state_service.dart

/// Service to track the last visited route for each navigation section.
/// This allows the app to remember where the user was when switching tabs.
class NavigationStateService {
  NavigationStateService._();
  
  static final NavigationStateService _instance = NavigationStateService._();
  static NavigationStateService get instance => _instance;
  
  // Store the last route for each tab section
  String? _lastHomeRoute;
  String? _lastControlRoute;
  String? _lastLearnRoute;
  String? _lastMyClassRoute;
  String? _lastSettingsRoute;
  
  // Current active route (always up-to-date)
  String _currentRoute = '/';
  
  /// Get the current route the user is on (always up-to-date)
  String get currentRoute => _currentRoute;
  
  /// Updates the last route for the appropriate section based on the path
  void updateRoute(String path) {
    if (path.isEmpty) return;
    
    // Always update current route
    _currentRoute = path;
    
    if (path.startsWith('/learn')) {
      _lastLearnRoute = path;
    } else if (path.startsWith('/control')) {
      _lastControlRoute = path;
    } else if (path.startsWith('/my-class') || path.startsWith('/class')) {
      _lastMyClassRoute = path;
    } else if (path.startsWith('/settings')) {
      _lastSettingsRoute = path;
    } else if (path == '/' || path.startsWith('/home')) {
      _lastHomeRoute = path;
    }
  }
  
  /// Gets the route to navigate to for a given tab index.
  /// Returns the last visited route in that section, or the default root route.
  String getRouteForTab(int tabIndex) {
    return switch (tabIndex) {
      0 => _lastHomeRoute ?? '/',
      1 => _lastControlRoute ?? '/control',
      2 => _lastLearnRoute ?? '/learn',
      3 => _lastMyClassRoute ?? '/my-class',
      4 => _lastSettingsRoute ?? '/settings',
      _ => '/',
    };
  }
  
  /// Gets the root (default) route for a given tab index.
  /// Used when user clicks the same tab to go back to the main menu.
  String getRootRouteForTab(int tabIndex) {
    return switch (tabIndex) {
      0 => '/',
      1 => '/control',
      2 => '/learn',
      3 => '/my-class',
      4 => '/settings',
      _ => '/',
    };
  }
  
  /// Clears all remembered routes (useful for logout or reset scenarios)
  void clearAll() {
    _lastHomeRoute = null;
    _lastControlRoute = null;
    _lastLearnRoute = null;
    _lastMyClassRoute = null;
    _lastSettingsRoute = null;
  }
  
  /// Clears the remembered route for a specific section
  void clearSection(int tabIndex) {
    switch (tabIndex) {
      case 0:
        _lastHomeRoute = null;
        break;
      case 1:
        _lastControlRoute = null;
        break;
      case 2:
        _lastLearnRoute = null;
        break;
      case 3:
        _lastMyClassRoute = null;
        break;
      case 4:
        _lastSettingsRoute = null;
        break;
    }
  }
}
