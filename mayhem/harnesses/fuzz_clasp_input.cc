// Feed a problem to clasp the way `clasp <file>` does: ClaspFacade::start(config, istream) detects
// the format from the first character (aspif, smodels, DIMACS/WCNF, OPB/WBO; clasp/src/parser.cpp)
// and parses it into the logic-program / SAT / PB builder; then prepare (preprocessing) and a
// conflict-bounded search for one model. Input errors are reported by throwing std::exception.
#include <clasp/clasp_facade.h>
#include <cstddef>
#include <cstdint>
#include <exception>
#include <sstream>
#include <string>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    std::istringstream in(std::string(reinterpret_cast<const char *>(data), size));
    try {
        Clasp::ClaspConfig cfg;
        cfg.solve.numModels = 1;
        cfg.solve.limit = Clasp::SolveLimits(20000, 1000);
        Clasp::ClaspFacade facade;
        facade.start(cfg, in);
        while (facade.read()) {}
        facade.prepare();
        if (facade.prepared()) { facade.solve(); }
    } catch (const std::exception &) {}
    return 0;
}
