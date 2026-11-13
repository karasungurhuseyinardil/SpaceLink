# platform/

Only place in the client where platform-specific code (`dart:io`, plugins,
method channels, web/native conditional imports, video decoder bindings) may
live. Everything else in `lib/` must stay platform-neutral.

- `platform_services.dart`: import this. Picks the implementation at compile time.
- `platform_services_native.dart`: mDNS discovery through the `nsd` plugin, device name.
- `platform_services_web.dart`: browsers cannot do mDNS; reports discovery as unsupported.
