# Defect index

Twenty-four defects, most of which failed **silently**. Grouped by the shape of the
failure, because that is what made them hard: a green pipeline, a 200 response, or a
function returning 0 told me nothing.

## Class A — the build produced a wrong artefact (5)

| # | Defect | How it hid |
|---|---|---|
| 1 | built from a tree predating the extern-C fix | the object had 0 cloud symbols; source looked right |
| 2 | bridge js copied but not passed as --pre-js | page never defined B3DCloud |
| 3 | no LINK_DEPENDS for that js | edits to the bridge never relinked |
| 4 | heredoc ate the CMake variable | patch no-opped and exited 0 |
| 5 | patch script edited a copy in /tmp | printed ALL-PASS, real file untouched |

Caught by asserting on artefacts, not on step exit codes. #4 and #5 are why
`patch-selftest.sh` exists, with a malformed-input case that must exit 1.

## Class B — the wasm/page bridge disagreed on its contract (9)

| # | Defect | How it hid |
|---|---|---|
| 6 | `Module._fn()` instead of `Module.wxCall` | events never arrived |
| 7 | hand-rolled lengthBytesUTF8/_malloc/stringToUTF8 | leak or double free |
| 8 | cloud ops posted to B3DLan (the printer helper) | requests silently dropped |
| 9 | reply id sent as a string, C++ wants is_number_integer() | replies never matched |
| 10 | relayed replies had no page-side waiter | replies discarded |
| 17 | module-scope location access in a --pre-js | one throw aborts the whole module |
| 18 | empty catch around stringToNewUTF8 | event swallowed with no log |
| 19 | callback setters dropped the callback when g_cloud was null | login succeeded, app never told |
| 21 | wxCall false means both "loading" and "not posted" | double free |

Every one of these fails as "nothing happens". All nine were found by **reading the
other side of the boundary**, never by a test. That habit is the single most useful
thing this project produced.

## Class C — the server reported success without doing the work (5)

| # | Defect | How it hid |
|---|---|---|
| 11 | `new WebSocket` in Node 18 (no global until 22) | promise resolved empty, login always "rejected" |
| 12 | login phase never reset between attempts | a stale failed/signed_in answered for the next attempt |
| 22 | no escaping in the tab-separated wire protocol | one newline in a JSON payload misaligned everything after it |
| 23 | seed tested "dir does not exist" on a persistent volume | seeding skipped for every session after the first restart |
| 24 | seq restarts at 1 while the agents volume persists | a new visitor could inherit the previous visitor session |

#11 and #12 both produced the *correct-looking* status text for the wrong reason.
#24 is the one with a security consequence: it could hand one visitor another
visitor signed-in session.

## Class D — static serving lied (2)

| # | Defect | How it hid |
|---|---|---|
| 13 | 274 MB of resources/ never bundled | every wxWebView page 404 |
| 14 | try_files with a trailing =404 (invalid placement) | missing files answered 200 with the app shell |

#14 is worth remembering on its own: the trailing =404 is discarded, so index.html
kept winning and the fake 200 **survived an entire rebuild**. Only re-running the
same probe exposed it.

## Class E — accounting and gates (3)

| # | Defect | How it hid |
|---|---|---|
| 15 | release published a bundle with no pages (warning, not error) | a warning at minute 50 is the same as no check |
| 16 | both bridges opened a socket at load; the gateway forks per connection | two agentd children per page load, ~7 MB wasted |
| 20 | the eighth callback setter, missed while fixing the other seven | same bug, one line further down |

## Five things I would do differently

1. **Read the neighbouring implementation first.** Six of the nine Class B defects
   were my own version of something `lan-printer-link.js` already did correctly.
2. **Assert on artefacts, not exit codes.** All five Class A defects exited 0.
3. **When a check finds one instance, grep for the shape.** #20 was found that way
   immediately after #19 was fixed by hand.
4. **A gate with a high false-positive rate gets ignored.** `check-build-sync.sh`
   first fired on its own commit; narrowed to paths that enter the bundle.
5. **Re-measure before reporting a number.** `agentd 1 -> 9` looked like a leak and
   was reaping latency; one sample after a burst is not evidence.