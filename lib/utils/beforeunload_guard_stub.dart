// Stub for non-web: no-op (no beforeunload).

/// Sets or clears the "unsaved changes" guard for browser beforeunload/refresh/close.
/// On non-web this is a no-op.
void setBeforeUnloadGuard(bool Function()? getHasUnsaved) {}
