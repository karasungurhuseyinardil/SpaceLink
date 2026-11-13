// Entry point to platform-specific services. Picks the native (dart:io)
// or web implementation at compile time.
export 'platform_services_web.dart'
    if (dart.library.io) 'platform_services_native.dart';
