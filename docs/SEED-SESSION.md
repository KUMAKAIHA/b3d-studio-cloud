# Starting a session already signed in

`B3D_AGENT_SEED` points at a config directory produced by a real BambuStudio
sign-in. Every new session copies it before the agent initialises, so the session
begins logged in — **no browser, no ticket, nothing of ours storing credentials**.

## Why a seed and not a login form

The in-app login dialog cannot work in this build (`LOGIN-LIMIT.md`): the webview
port refuses to embed a cross-origin page and opens it in a `noopener` tab, so the
ticket can never come back. The plugin, however, keeps its session token inside
`set_config_dir()`, which means the signed-in state is just files.

## Measured behaviour

`agentd` assigns session directories by counter:

```cpp
snprintf(dir, sizeof dir, "%s/s%06d", cfg_root.c_str(), seq);
```

so a session cannot be told in advance which directory it will get. That is why the
seed is copied **at fork time**, not by pre-populating a fixed path:

```cpp
const char *seed = getenv("B3D_AGENT_SEED");
if (seed && *seed && access(dir, F_OK) != 0) {
    mkdir(dir, 0700);
    int rc = system((std::string("cp -a '") + seed + "/.' '" + dir + "/' 2>/dev/null").c_str());
    LOG("session %d seeded from %s (rc=%d)", seq, seed, rc);
}
```

Verified the file still compiles: `g++ -fsyntax-only` with the project's include
paths and `-DB3D_CLIENT_VERSION="test"` reports **errors=0**.

## Usage

```sh
# On a machine with a GUI: sign in with BambuStudio, then copy its config dir
#   Linux    ~/.config/BambuStudio
#   macOS    ~/Library/Application Support/BambuStudio
#   Windows  %APPDATA%\BambuStudio

scp -r BambuStudio root@192.168.100.211:/opt/b3d/container-agents/seed

docker run ... -e B3D_AGENT_SEED=/var/lib/b3d/seed ...
```

The boot log then shows `session N seeded from /var/lib/b3d/seed (rc=0)` per session.

## What to verify, and what is not claimed

```
open the app  ->  b3dCloudStatus()  must return true
                  the Device tab must list the account's printers
```

**Not claimed:** that a signed-in directory from one BambuStudio version works with
the plugin version in this image. The token format is the plugin's, and the image
downloads 02.09.02.50 — a directory from an older desktop build may be rejected. If
it is, the boot log's `rc` is 0 (the copy worked) while `is_login` stays 0, which
tells you the copy was fine and the token was not.

## Isolation note

Each session copies into its own `s00NNNN` directory, so one visitor's seeded state
is not shared with another. Seeding is therefore only appropriate when **every**
session should start from the same account — for per-visitor accounts, leave
`B3D_AGENT_SEED` unset and let each visitor sign in through (B) or (C).
