# Roadmap

Planned or deferred, with the reason.

## Implemented in this update
- **Joystick mode** with smooth speed ramping and geodesic position updates.
- **GPX import/export in the UI**, including preservation of imported track geometry in saved routes.
- **Finite loop counts** for open routes (out-and-back round trips) and closed circuits.
- **Trip history** stored locally, with GPX export and deletion.
- **Network-path recovery trigger** when a simulation is disconnected and a usable network path returns.
- **DDI cache validation and staged replacement** to avoid keeping empty or malformed downloads.

## Still deferred / requires lower-level work
- **Native on-device pairing on iOS 27.** The current bundled FFI integration exposes tunnel creation for an existing RPPairing record, but this project does not yet contain the pair-setup/PIN callback implementation needed to create a new record. Continue using SideStore or an imported pairing file.
- **Cryptographic DDI pinning.** Structural validation is implemented, but a trusted, versioned checksum/signature manifest must be added before downloads can be considered cryptographically verified.
- **Per-install WireGuard keys.** They require changing the em_proxy integration to accept runtime-generated keys rather than its currently compiled key pair.
- **Tunnel port fallback** when 51820 is busy. The app reports the conflict instead.
- **Localization.**
- **Device and simulator slices of idevice built from source in CI**, which would allow the real backend in the Simulator.
- **Simulator screenshots in CI**: the step exists and is non-blocking; check that it captures the right moments.

## Tech debt
- Replace the deprecated `MKPlacemark`/`CLGeocoder` calls with the iOS 26 MapKit equivalents.
