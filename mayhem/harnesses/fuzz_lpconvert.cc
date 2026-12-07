// Mirror lpconvert's run() (clasp/libpotassco/app/lpconvert.cpp): aspif input is converted to
// smodels (SmodelsConvert) or ground text, smodels input to aspif or ground text. The first byte
// selects the options (bit 0 --text, bit 1 --potassco, bit 2 --filter), the rest is the program.
#include <potassco/aspif.h>
#include <potassco/aspif_text.h>
#include <potassco/convert.h>
#include <potassco/smodels.h>
#include <cctype>
#include <cstddef>
#include <cstdint>
#include <exception>
#include <sstream>
#include <string>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    if (size < 2) { return -1; }
    const bool text = data[0] & 1, potassco = data[0] & 2, filter = data[0] & 4;
    std::istringstream in(std::string(reinterpret_cast<const char *>(data + 1), size - 1));
    std::ostringstream os;
    // lpconvert rejects anything else with "Unrecognized input format!" before reading.
    if (!(in.peek() == 'a' || std::isdigit(in.peek()))) { return 0; }
    try {
        Potassco::AspifTextOutput textOut(os);
        if (in.peek() == 'a') {
            Potassco::SmodelsOutput writer(os, potassco, 0);
            Potassco::SmodelsConvert smodels(writer, potassco);
            Potassco::readAspif(in, !text ? static_cast<Potassco::AbstractProgram &>(smodels) : textOut);
        } else {
            Potassco::AspifOutput aspif(os);
            Potassco::SmodelsInput::Options opts;
            if (potassco) {
                opts.enableClaspExt().convertEdges().convertHeuristic();
                if (filter) { opts.dropConverted(); }
            }
            Potassco::readSmodels(in, !text ? static_cast<Potassco::AbstractProgram &>(aspif) : textOut, 0, opts);
        }
    } catch (const std::exception &) {}
    return 0;
}
