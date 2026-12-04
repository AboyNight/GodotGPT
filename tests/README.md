# Core mathematical checks

Run from the project root with Godot 4.7.x:

```powershell
godot --headless --path . --script res://tests/run_core_tests.gd
```

The test runner checks:
- Two-bone arm IK reaches a reachable target while preserving both limb lengths.
- Two-bone arm IK clamps an unreachable target and reports it as unreachable.
- PD control produces zero torque at zero pose and velocity error.
- PD control clamps torque to the configured maximum.
- Linear spring-damper force respects its configured maximum.

These are isolated mathematical checks. They do not replace in-engine tests of Jolt contacts, whole-body stability, foot locking, or animation playback.
