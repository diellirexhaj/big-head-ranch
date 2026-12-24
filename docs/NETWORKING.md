# Networking

## Topology
Listen server, host = peer 1, max 10 players. Transports: `SteamMultiplayerPeer` (GodotSteam 4.24, Steam lobbies, App ID 480) and `ENetMultiplayerPeer` (direct IP, port **24565**, local testing). Same game code on both.

## Authority
| Thing | Authority | Sync |
|---|---|---|
| Own character (movement, anim state, ragdoll trigger) | owner | unreliable snapshots ~30 Hz → 100 ms interpolation buffer on remotes |
| Vehicle | current driver (host when empty) | ~30 Hz pos/rot/vel snapshots, interpolation + light extrapolation |
| Wallet, inventory, crops, animals, time, missions, shop stock | host | clients call `request_*` RPCs → host validates → broadcasts results |
| Ragdoll | owner sends event (impulse) | remotes simulate cosmetically |

## Safety
- `allow_object_decoding` stays false. RPC args are plain ints/floats/strings/arrays/dicts only.
- Every `request_*` handler checks `multiplayer.get_remote_sender_id()`, argument types and ranges, and rate-limits.
- Never load Resources from network data or `user://`.

## Budget
Target host upload < 500 KB/s with 10 players. **Measured 2026-11-09:** 10 players (bots driving, farming, throwing snowballs) → host upload ~190 KB/s, download ~105 KB/s, 0 errors over 15 minutes, no state desync.

## Things that keep logs clean
- Per-node state RPCs go only to `Net.targets()` (peers that finished spawning the world), never `.rpc()` broadcast.
- Vehicle state RPCs are `any_peer` and dropped if the sender isn't the current driver (authority moves between drivers).
- Remote players sit on collision layer 8 so a driver's car doesn't hit a friend's interpolated capsule like a wall; the victim's own machine detects the hit and ragdolls.
- All float/vector RPC args are checked with `is_finite()`; only the real host (`Net.hosting`) ever writes a save.
