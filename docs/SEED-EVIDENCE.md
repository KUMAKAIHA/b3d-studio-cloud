# What a signed-in plugin leaves on disk — and what we cannot know yet

Route A ("reuse a desktop sign-in directory") is the recommended way to avoid the browser
login problem. To know whether it can work, one needs to know what the plugin writes when
someone signs in. Measured so far:

## A session directory contains almost nothing

```
/var/lib/b3d/agents/s000074/
  BambuNetworkEngine.conf     32 bytes
  log/                       (plugin log)
```

That is the entire footprint of an unauthenticated session.

## The 32 bytes are not a credential — they are the same everywhere

```
04d61977909b24948d6fbfea6ef25d13  s000070/BambuNetworkEngine.conf
04d61977909b24948d6fbfea6ef25d13  s000071/BambuNetworkEngine.conf
04d61977909b24948d6fbfea6ef25d13  s000072/BambuNetworkEngine.conf
04d61977909b24948d6fbfea6ef25d13  s000073/BambuNetworkEngine.conf
04d61977909b24948d6fbfea6ef25d13  s000074/BambuNetworkEngine.conf
```

**Identical across every session.** None of them is signed in, so this is a default/
template value, not a per-user token. Its content is opaque binary (od shows no readable
structure) and it carries no account identity.

## What this means for route A

| Question | Status |
|---|---|
| is the signed-in state file-backed? | **assumed yes**, and the plugin documents `set_config_dir` as where it keeps its session — but not measured |
| does signing in add files to that directory? | **unknown** — no signed-in directory has ever been seen here |
| would copying such a directory reproduce a session? | **unknown** |

So route A remains **unverified**, and the honest reason is not that it is dubious — it is
that it has never been attempted with a real sign-in. The four `test-seed*.sh` scripts
exercise the copy mechanism with synthetic directories, which proves the *copy* works and
nothing about the *credential*.

## The cheapest experiment that would settle it

On a machine with a desktop BambuStudio: sign in, then list its config directory before and
after. If files appear or their hashes change, route A is viable and the copy is worth
shipping; if nothing changes, the session lives somewhere else and route A should be
dropped from the documentation rather than recommended.

That is a human step, like the account itself.