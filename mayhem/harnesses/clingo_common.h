// Shared helpers for the clingo C-API harnesses (mayhem/ layer, not upstream code).
#pragma once
#include <clingo.h>
#include <cstddef>
#include <cstdint>
#include <string>

// Swallow warnings: they are per-input diagnostics, not findings, and printing them slows fuzzing.
static void silent_logger(clingo_warning_t, char const *, void *) {}

// clingo_control_add / clingo_ast_parse_string take a NUL-terminated C string (clingo.h), so the
// fuzz buffer is copied into a std::string first.
static inline std::string as_cstring(const uint8_t *data, size_t size) {
    return std::string(reinterpret_cast<const char *>(data), size);
}
