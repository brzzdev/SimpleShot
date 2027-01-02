# Choosing a Target is plain AppKit

SimpleShot's state lives in TCA 2, except while the user chooses a Target on the Frozen Screen. That part changes with every pointer move, nothing else reads it, and it ends in one answer: a Target, or a cancel. So it is an AppKit screen behind a dependency. A feature asks for a Target and waits, and the rules for drawing, moving, and switching are a plain value type in `Models`, tested without a window or a store.

## Considered Options

- **A TCA 2 feature like the rest.** One way of working throughout, and its tests would use the same store. But every pointer move would go through the store, for state that no other feature needs.
