# Initialisation order: why `create_agent` comes before `set_config_dir`

This looks wrong at a glance and is not. Worth writing down because it looks like a
session-isolation bug and is not one.

## The order in `agentd`

```cpp
void* agent = api.create_agent(logdir);        // line 368
if (!agent) { send_event("fatal", ...); return 1; }
if (api.set_config_dir) api.set_config_dir(agent, cfg_dir);   // line 375
if (api.init_log)       api.init_log(agent);
api.set_cert_file(agent, cert_dir, "slicer_base64.cer");
... callbacks, country code, start
```

The config directory is set **after** the agent exists. That is forced by the signature:

```cpp
typedef void* (*func_create_agent)(std::string log_dir);
```

`create_agent` takes a **log** directory and returns the agent pointer. There is no way to
pass a config directory into the constructor — `set_config_dir(agent, dir)` is the only
door, and it needs the pointer first.

So the sequence is not a mistake, and it matches what the desktop application does:

```cpp
GUI_App.cpp:4178   m_agent->set_config_dir(data_directory);
```

also called after the agent was created.

## Why this matters for per-user isolation

The claim is "each session gets its own plugin state". That holds only because
`set_config_dir` runs before the plugin does anything that writes:

| Step | Writes state? |
|---|---|
| `create_agent(logdir)` | only the log directory it is given, which is already per-session |
| `set_config_dir(cfg_dir)` | redirects all later state into the session directory |
| `init_log`, certs, callbacks | after the redirect |
| `start()` | after |

Measured earlier: opening a session created `s000074` containing `log/`, and nothing
appeared in any other directory. So the redirect happens before any real state is
written.

## How the symbols are obtained at all

`NetworkAgent.cpp:310` onwards:

```cpp
create_agent_ptr = reinterpret_cast<func_create_agent>(
    get_network_function("bambu_network_create_agent"));
```

one `get_network_function` call per symbol. Each of those consults the lookup table, and
each miss prints

```
can not find function bambu_network_<name>
```

— which is exactly the log line this project uses as its acceptance signal. The 84 names
counted earlier are the distinct ones the application reached for during a run.

## The short version

* `create_agent(log_dir)` -> agent pointer;
* `set_config_dir(agent, cfg_dir)` -> per-session state from here on;
* the order is required by the signatures, not a design choice;
* isolation holds because the redirect precedes all state writes, which was measured.