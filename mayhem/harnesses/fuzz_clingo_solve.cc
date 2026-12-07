// Parse, ground and solve an ASP program through the public C API (clingo.h): adds clasp
// preprocessing, search for one model (conflict-bounded by clasp's own --solve-limit), and model
// symbol printing on top of the grounding path.
#include "clingo_common.h"
#include <vector>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    std::string prg = as_cstring(data, size);
    char const *args[] = {"--models=1", "--solve-limit=20000"};
    clingo_control_t *ctl = nullptr;
    if (!clingo_control_new(args, 2, silent_logger, nullptr, 20, &ctl)) { return 0; }
    clingo_part_t part = {"base", nullptr, 0};
    clingo_solve_handle_t *h = nullptr;
    if (clingo_control_add(ctl, "base", nullptr, 0, prg.c_str()) &&
        clingo_control_ground(ctl, &part, 1, nullptr, nullptr) &&
        clingo_control_solve(ctl, clingo_solve_mode_yield, nullptr, 0, nullptr, nullptr, &h)) {
        clingo_model_t const *m = nullptr;
        if (clingo_solve_handle_model(h, &m) && m != nullptr) {
            size_t n = 0;
            if (clingo_model_symbols_size(m, clingo_show_type_shown, &n)) {
                std::vector<clingo_symbol_t> syms(n);
                if (clingo_model_symbols(m, clingo_show_type_shown, syms.data(), n)) {
                    for (auto s : syms) {
                        size_t len = 0;
                        if (clingo_symbol_to_string_size(s, &len)) {
                            std::string buf(len, '\0');
                            clingo_symbol_to_string(s, &buf[0], len);
                        }
                    }
                }
            }
        }
        clingo_solve_handle_close(h);
    }
    clingo_control_free(ctl);
    return 0;
}
