// Line protocol between the gateway and agentd.
//
//   request : <id>\t<command>\t<payload>\n
//   response: <id>\tok\t<payload>\n        <id>\terr\t<code>:<message>\n
//   event   : -\t<name>\t<payload>\n
//
// payload is opaque UTF-8; the gateway owns the JSON, not us.
#pragma once
#include <string>
#include <vector>

namespace proto {

// Split on 'sep' into at most max_parts pieces (the last keeps any remainder).
inline std::vector<std::string> split(const std::string& s, char sep, int max_parts) {
    std::vector<std::string> out;
    if (max_parts <= 1) { out.push_back(s); return out; }
    size_t start = 0;
    while ((int)out.size() < max_parts - 1) {
        size_t p = s.find(sep, start);
        if (p == std::string::npos) break;
        out.emplace_back(s.substr(start, p - start));
        start = p + 1;
    }
    out.emplace_back(s.substr(start));
    return out;
}

}  // namespace proto
