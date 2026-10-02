#include <stdio.h>
#include "zpp_lexer.h"

/* Quote payloads for inspection. These display escapes are not Z++ source. */
static void print_text(ZppText text)
{
    putchar('"');
    for (size_t i = 0; i < text.length; ++i) {
        unsigned char byte = (unsigned char)text.data[i];
        switch (byte) {
        case '\n': fputs("\\n", stdout); break;
        case '\t': fputs("\\t", stdout); break;
        case '\r': fputs("\\r", stdout); break;
        case '\\': fputs("\\\\", stdout); break;
        case '"': fputs("\\\"", stdout); break;
        default:
            if (byte < 32 || byte >= 127) printf("\\x%02X", (unsigned)byte);
            else putchar(byte);
        }
    }
    putchar('"');
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "Usage: zpp-tokens <source.zpp>\n");
        return 2;
    }
    FILE *input = fopen(argv[1], "rb");
    if (!input) { perror(argv[1]); return 2; }

    ZppLexerContext context;
    zpp_lexer_context_init(&context, argv[1]);
    yyscan_t scanner;
    if (zpp_lex_init_extra(&context, &scanner)) {
        fputs("cannot initialize lexer\n", stderr);
        fclose(input);
        return 2;
    }
    zpp_set_in(input, scanner);
    int token;
    ZPP_STYPE value = {0};
    ZppLocation loc = {0};
    while ((token = zpp_lex(&value, &loc, scanner)) != 0) {
        if (token == ZPP_error) break;
        printf("%zu:%zu-%zu:%zu  %s", loc.first_line, loc.first_column,
               loc.last_line, loc.last_column, zpp_token_name(token));
        if (zpp_token_has_text(token)) {
            fputs("  ", stdout);
            print_text(value.text);
            zpp_text_dispose(&value.text);
        }
        putchar('\n');
    }
    if (context.failed) {
        fprintf(stderr, "%s:%zu:%zu: lexical error: %s\n", context.filename,
                context.error_location.first_line, context.error_location.first_column,
                context.error_message);
    } else {
        printf("%zu:%zu  EOF\n", loc.first_line, loc.first_column);
    }
    int failed = context.failed;
    zpp_lex_destroy(scanner);
    zpp_lexer_context_dispose(&context);
    if (fclose(input) != 0 || fflush(stdout) != 0) return 2;
    return failed ? 1 : 0;
}
