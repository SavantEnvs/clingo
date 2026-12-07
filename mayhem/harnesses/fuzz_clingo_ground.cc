// Parse + ground a non-ground ASP program through the public C API (clingo.h):
// lexer/parser, program rewriting (incl. IESolver bound computation in libgringo/src/term.cc),
// safety checking and the grounder. No solving.
#include "clingo_common.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    std::string prg = as_cstring(data, size);
    clingo_control_t *ctl = nullptr;
    if (!clingo_control_new(nullptr, 0, silent_logger, nullptr, 20, &ctl)) { return 0; }
    if (clingo_control_add(ctl, "base", nullptr, 0, prg.c_str())) {
        clingo_part_t part = {"base", nullptr, 0};
        clingo_control_ground(ctl, &part, 1, nullptr, nullptr);
    }
    clingo_control_free(ctl);
    return 0;
}
