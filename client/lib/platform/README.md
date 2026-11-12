# platform/

Only place in the client where platform-specific code (method channels,
conditional imports for web vs native, video decoder bindings) may live.
Everything else in `lib/` must stay platform-neutral.

Empty until milestone 2.
