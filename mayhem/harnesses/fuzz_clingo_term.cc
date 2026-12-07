// Parse a ground term (clingo_parse_term: ground term lexer/grammar and term evaluation), print it,
// and re-parse the printed form.
#include "clingo_common.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    std::string str = as_cstring(data, size);
    clingo_symbol_t sym;
    if (!clingo_parse_term(str.c_str(), silent_logger, nullptr, 20, &sym)) { return 0; }
    size_t len = 0;
    if (!clingo_symbol_to_string_size(sym, &len)) { return 0; }
    std::string buf(len, '\0');
    if (!clingo_symbol_to_string(sym, &buf[0], len)) { return 0; }
    clingo_symbol_t again;
    clingo_parse_term(buf.c_str(), silent_logger, nullptr, 20, &again);
    return 0;
}
