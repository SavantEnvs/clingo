// Parse an ASP program into ASTs (clingo_ast_parse_string), print each AST back to text,
// deep-copy it, and feed it to a program builder (rewriting into the grounder's input), without
// grounding.
#include "clingo_common.h"

namespace {
struct Ctx {
    clingo_program_builder_t *builder;
    bool ok;
};

bool on_ast(clingo_ast_t *ast, void *data) {
    Ctx *ctx = static_cast<Ctx *>(data);
    size_t len = 0;
    if (clingo_ast_to_string_size(ast, &len)) {
        std::string buf(len, '\0');
        clingo_ast_to_string(ast, &buf[0], len);
    }
    clingo_ast_t *copy = nullptr;
    if (clingo_ast_deep_copy(ast, &copy)) { clingo_ast_release(copy); }
    if (ctx->ok) { ctx->ok = clingo_program_builder_add(ctx->builder, ast); }
    return true;
}
} // namespace

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    std::string prg = as_cstring(data, size);
    clingo_control_t *ctl = nullptr;
    if (!clingo_control_new(nullptr, 0, silent_logger, nullptr, 20, &ctl)) { return 0; }
    Ctx ctx{nullptr, false};
    if (clingo_program_builder_init(ctl, &ctx.builder) && clingo_program_builder_begin(ctx.builder)) {
        ctx.ok = true;
        clingo_ast_parse_string(prg.c_str(), on_ast, &ctx, nullptr, silent_logger, nullptr, 20);
        clingo_program_builder_end(ctx.builder);
    }
    clingo_control_free(ctl);
    return 0;
}
