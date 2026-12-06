# Session directories: what they hold, and why they need a cap

## Measured state

```
/var/lib/b3d/agents        21 directories, 636 KB total
s000001/BambuNetworkEngine.conf   32 bytes, encrypted (binary, not text)
s000001/log/log/*.enc             3–4 KB each, plugin-encrypted
highest slot in use               s000021
```

## What an old directory does and does not expose

| Question | Answer |
| --- | --- |
| does a new session read an old dir? | **no** — slots are taken only when missing or empty |
| is the conf readable? | no, it is plugin-encrypted binary |
| are the logs readable? | no, `.enc`; the first bytes are the plugin own header, not text |
| can one visitor reach another`s session? | no, and that was verified separately with two live sessions taking s000009/s000010 |

So the accumulation is **not a confidentiality problem**. It is a housekeeping one:
636 KB today, growing by ~30 KB per connection forever.

## Why it still needs a cap

Two costs, both slow rather than sharp:

1. disk grows without bound (the host already reached 81% from images alone);
2. `ls /var/lib/b3d/agents` becomes a long list, which slows the slot search that now
   runs on every connection.

## The cap to add

Delete session directories whose newest file is older than N days **and** whose slot
is not currently held by a live child. The plugin closes its own files when the child
exits, so an old directory is inert. Suggested: 7 days, checked at boot rather than
per connection so the steady state costs nothing.

Not implemented yet — writing it down first because the failure mode of getting it
wrong is deleting a directory that a live session is using, and that is worth designing
against rather than discovering.

## What this means for the deployment today

Nothing breaks. 636 KB and 21 slots are fine. If the instance is left running for
months with many visitors, the cap becomes worth implementing — the numbers above are
the baseline to compare against.