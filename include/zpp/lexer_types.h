#ifndef ZPP_LEXER_TYPES_H
#define ZPP_LEXER_TYPES_H

#include <stddef.h>

/* Source positions are one-based; the end position is exclusive.
 * Columns count source bytes, with tabs advancing to eight-column stops. */
typedef struct ZppLocation {
    size_t first_line, first_column;
    size_t last_line, last_column;
} ZppLocation;

/* Owned, length-aware, NUL-terminated bytes. Numeric tokens retain their
 * spelling until the language's numeric representation is finalized. */
typedef struct ZppText {
    char *data;
    size_t length;
} ZppText;

typedef struct ZppLexerContext {
    const char *filename;             /* Borrowed; must outlive the scanner. */
    size_t line, column;
    size_t parens, brackets, braces;
    int line_has_token, can_end_statement;
    int failed;
    const char *error_message;        /* Static diagnostic text. */
    ZppLocation error_location;
    ZppLocation opening_location;
    char *string_data;
    size_t string_length, string_capacity;
} ZppLexerContext;

/* Use a fresh context and scanner for each source file. */
void zpp_lexer_context_init(ZppLexerContext *context, const char *filename);
void zpp_lexer_context_dispose(ZppLexerContext *context);
void zpp_text_dispose(ZppText *text);
const char *zpp_token_name(int token);
int zpp_token_has_text(int token);

#endif
