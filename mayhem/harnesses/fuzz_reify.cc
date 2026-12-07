// Reify an aspif program into facts, like the `reify` tool (libreify): first byte selects
// --sccs (bit 0) and --steps (bit 1), the rest is the aspif input. Errors throw std::exception.
#include <reify/program.hh>
#include <cstddef>
#include <cstdint>
#include <exception>
#include <sstream>
#include <string>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    if (size < 1) { return -1; }
    uint8_t opts = data[0];
    std::istringstream in(std::string(reinterpret_cast<const char *>(data + 1), size - 1));
    std::ostringstream out;
    try {
        Reify::Reifier reifier(out, (opts & 1) != 0, (opts & 2) != 0);
        reifier.parse(in);
    } catch (const std::exception &) {}
    return 0;
}
