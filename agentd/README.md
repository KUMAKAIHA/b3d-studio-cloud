# agentd

Native host process that owns the **real** `libbambu_networking.so`.

## Contract

`dlopen` once in the parent, then `fork()` per end-user session. Each child:

1. `create_agent(<per-user log dir>)`
2. `set_config_dir`, `set_country_code`, `init_log`, `start`
3. serves that user's JSON-RPC over a socketpair inherited from the parent

Children never share state — they only share read-only plugin pages (COW).

## Why fork instead of threads

The plugin keeps its agent in process globals. Three `create_agent()` calls in one
process return the same pointer, so threads cannot separate accounts. `fork()` is
the only cheap way to get N independent copies of those globals.
