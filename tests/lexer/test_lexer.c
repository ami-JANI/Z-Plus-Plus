#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "zpp_lexer.h"

static size_t cases;
#define CHECK(condition) do { if (!(condition)) { \
    fprintf(stderr, "FAIL at %s:%d: %s\n", __FILE__, __LINE__, #condition); \
    exit(1); \
} } while (0)

typedef struct Fixture {
    ZppLexerContext context;
    yyscan_t scanner;
    YY_BUFFER_STATE buffer;
} Fixture;

static void start(Fixture *f, const char *source, size_t length)
{
    zpp_lexer_context_init(&f->context, "test.zpp");
    CHECK(zpp_lex_init_extra(&f->context, &f->scanner) == 0);
    f->buffer = zpp__scan_bytes(source, (int)length, f->scanner);
    CHECK(f->buffer != NULL);
}

static void finish(Fixture *f)
{
    zpp__delete_buffer(f->buffer, f->scanner);
    CHECK(zpp_lex_destroy(f->scanner) == 0);
    zpp_lexer_context_dispose(&f->context);
}

static void tokens(const char *source, const int *expected, size_t count)
{
    Fixture f;
    start(&f, source, strlen(source));
    ZPP_STYPE value = {0};
    ZppLocation loc;
    for (size_t i = 0; i < count; ++i) {
        int actual = zpp_lex(&value, &loc, f.scanner);
        if (actual != expected[i]) {
            fprintf(stderr, "Source: %s\nToken %zu: expected %s, got %s\n",
                    source, i, zpp_token_name(expected[i]), zpp_token_name(actual));
            CHECK(actual == expected[i]);
        }
        CHECK(strcmp(zpp_token_name(actual), "UNKNOWN_TOKEN") != 0);
        if (zpp_token_has_text(actual)) zpp_text_dispose(&value.text);
    }
    CHECK(zpp_lex(&value, &loc, f.scanner) == 0);
    CHECK(zpp_lex(&value, &loc, f.scanner) == 0); /* No repeated synthetic NL. */
    CHECK(!f.context.failed);
    finish(&f);
    ++cases;
}

#define TOKENS(source, ...) tokens(source, (const int[]){__VA_ARGS__}, \
    sizeof((const int[]){__VA_ARGS__}) / sizeof(int))

static void payload(const char *source, int expected_token, const char *expected)
{
    Fixture f;
    start(&f, source, strlen(source));
    ZPP_STYPE value = {0};
    ZppLocation loc;
    CHECK(zpp_lex(&value, &loc, f.scanner) == expected_token);
    CHECK(value.text.length == strlen(expected));
    CHECK(memcmp(value.text.data, expected, value.text.length + 1) == 0);
    CHECK(loc.first_line == 1 && loc.first_column == 1);
    CHECK(loc.last_line == 1 && loc.last_column == strlen(source) + 1);
    zpp_text_dispose(&value.text);
    CHECK(zpp_lex(&value, &loc, f.scanner) == TOK_NEWLINE);
    CHECK(loc.first_column == strlen(source) + 1);
    CHECK(loc.first_column == loc.last_column);
    CHECK(zpp_lex(&value, &loc, f.scanner) == 0);
    finish(&f);
    ++cases;
}

static void invalid_bytes(const char *source, size_t length, const char *message,
                          size_t line, size_t column)
{
    Fixture f;
    start(&f, source, length);
    ZPP_STYPE value = {0};
    ZppLocation loc;
    int token;
    do {
        token = zpp_lex(&value, &loc, f.scanner);
        if (zpp_token_has_text(token)) zpp_text_dispose(&value.text);
    } while (token != 0 && token != ZPP_error);
    if (token != ZPP_error) fprintf(stderr, "Unexpectedly accepted: %s\n", source);
    CHECK(token == ZPP_error && f.context.failed);
    if (!strstr(f.context.error_message, message))
        fprintf(stderr, "Expected error containing '%s', got '%s' for: %s\n",
                message, f.context.error_message, source);
    CHECK(strstr(f.context.error_message, message) != NULL);
    CHECK(f.context.error_location.first_line == line);
    CHECK(f.context.error_location.first_column == column);
    CHECK(zpp_lex(&value, &loc, f.scanner) == 0);
    CHECK(zpp_lex(&value, &loc, f.scanner) == 0);
    finish(&f);
    ++cases;
}

static void locations(void)
{
    const char *source = "\tlet x = \"a\\:b\"\r\n** c\r\n d **\rtea\n";
    const int expected[] = {TOK_LET, TOK_IDENTIFIER, TOK_ASSIGN, TOK_TEXT_LITERAL,
                            TOK_NEWLINE, TOK_IDENTIFIER, TOK_NEWLINE};
    const ZppLocation spans[] = {
        {1,9,1,12}, {1,13,1,14}, {1,15,1,16}, {1,17,1,23},
        {1,23,2,1}, {4,1,4,4}, {4,4,5,1}
    };
    Fixture f;
    start(&f, source, strlen(source));
    ZPP_STYPE value = {0};
    ZppLocation loc;
    for (size_t i = 0; i < sizeof(expected) / sizeof(*expected); ++i) {
        CHECK(zpp_lex(&value, &loc, f.scanner) == expected[i]);
        CHECK(loc.first_line == spans[i].first_line);
        CHECK(loc.first_column == spans[i].first_column);
        CHECK(loc.last_line == spans[i].last_line);
        CHECK(loc.last_column == spans[i].last_column);
        if (zpp_token_has_text(expected[i])) zpp_text_dispose(&value.text);
    }
    CHECK(zpp_lex(&value, &loc, f.scanner) == 0);
    CHECK(loc.first_line == 5 && loc.first_column == 1);
    finish(&f);
    ++cases;
}

static void independent_scanners(void)
{
    Fixture a, b;
    start(&a, "(a\nb)", 5);
    start(&b, "x\ny", 3);
    ZPP_STYPE value = {0};
    ZppLocation loc;
    CHECK(zpp_lex(&value, &loc, a.scanner) == TOK_LPAREN);
    CHECK(zpp_lex(&value, &loc, b.scanner) == TOK_IDENTIFIER);
    zpp_text_dispose(&value.text);
    CHECK(zpp_lex(&value, &loc, a.scanner) == TOK_IDENTIFIER);
    zpp_text_dispose(&value.text);
    CHECK(zpp_lex(&value, &loc, b.scanner) == TOK_NEWLINE);
    CHECK(zpp_lex(&value, &loc, a.scanner) == TOK_IDENTIFIER);
    CHECK(loc.first_line == 2);
    zpp_text_dispose(&value.text);
    finish(&a);
    finish(&b);
    ++cases;
}

static void large_string(void)
{
    size_t n = 100000;
    char *source = malloc(n + 3);
    char *expected = malloc(n + 1);
    CHECK(source && expected);
    source[0] = '"';
    memset(source + 1, 'x', n);
    source[n + 1] = '"';
    source[n + 2] = '\0';
    memset(expected, 'x', n);
    expected[n] = '\0';
    payload(source, TOK_TEXT_LITERAL, expected);
    free(source);
    free(expected);
}

static void file_buffer_boundaries(void)
{
    /* Exercise actual Flex file-buffer refill as well as scan_bytes(). */
    FILE *file = tmpfile();
    CHECK(file != NULL);
    CHECK(fputc('"', file) != EOF);
    for (size_t i = 0; i < 100000; ++i) CHECK(fputc('a', file) != EOF);
    CHECK(fputs("\\:\"\r\n42", file) >= 0);
    rewind(file);
    ZppLexerContext context;
    zpp_lexer_context_init(&context, "large.zpp");
    yyscan_t scanner;
    CHECK(zpp_lex_init_extra(&context, &scanner) == 0);
    zpp_set_in(file, scanner);
    ZPP_STYPE value = {0};
    ZppLocation loc;
    CHECK(zpp_lex(&value, &loc, scanner) == TOK_TEXT_LITERAL);
    CHECK(value.text.length == 100001 && value.text.data[100000] == '\n');
    CHECK(loc.last_column == 100005);
    zpp_text_dispose(&value.text);
    CHECK(zpp_lex(&value, &loc, scanner) == TOK_NEWLINE);
    CHECK(zpp_lex(&value, &loc, scanner) == TOK_INT_LITERAL);
    CHECK(loc.first_line == 2 && loc.first_column == 1);
    zpp_text_dispose(&value.text);
    CHECK(zpp_lex(&value, &loc, scanner) == TOK_NEWLINE);
    CHECK(zpp_lex(&value, &loc, scanner) == 0);
    CHECK(zpp_lex_destroy(scanner) == 0);
    zpp_lexer_context_dispose(&context);
    CHECK(fclose(file) == 0);
    ++cases;
}

static void oop_tokens(void)
{
    const struct { const char *spelling; int token; } keywords[] = {
        {"club", TOK_CLUB}, {"public", TOK_PUBLIC}, {"private", TOK_PRIVATE},
        {"protected", TOK_PROTECTED}, {"meta", TOK_META}, {"remix", TOK_REMIX},
        {"ts", TOK_SELF}
    };
    for (size_t i = 0; i < sizeof(keywords) / sizeof(*keywords); ++i) {
        char source[64];
        const int expected[] = {keywords[i].token, TOK_NEWLINE};
        CHECK(snprintf(source, sizeof(source), "%s\n", keywords[i].spelling) > 0);
        tokens(source, expected, 2);
        CHECK(strcmp(zpp_token_name(keywords[i].token), "UNKNOWN_TOKEN") != 0);
        CHECK(!zpp_token_has_text(keywords[i].token));
        CHECK(snprintf(source, sizeof(source), "%s2", keywords[i].spelling) > 0);
        payload(source, TOK_IDENTIFIER, source);
        CHECK(snprintf(source, sizeof(source), "%s_name", keywords[i].spelling) > 0);
        payload(source, TOK_IDENTIFIER, source);
        CHECK(snprintf(source, sizeof(source), "%s", keywords[i].spelling) > 0);
        source[0] = (char)(source[0] - 'a' + 'A');
        payload(source, TOK_IDENTIFIER, source);
    }
    TOKENS("member class virtual override this", TOK_IDENTIFIER, TOK_IDENTIFIER,
           TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS(": . -> :: $", TOK_COLON, TOK_DOT, TOK_ARROW, TOK_SCOPE, TOK_REF);
    TOKENS("::: : :: -> - > -= $name", TOK_SCOPE, TOK_COLON, TOK_COLON,
           TOK_SCOPE, TOK_ARROW, TOK_MINUS, TOK_GT, TOK_SUB_ASSIGN,
           TOK_REF, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("let alex = Player(10)\nalex.score\nts->score",
           TOK_LET, TOK_IDENTIFIER, TOK_ASSIGN, TOK_IDENTIFIER, TOK_LPAREN,
           TOK_INT_LITERAL, TOK_RPAREN, TOK_NEWLINE, TOK_IDENTIFIER, TOK_DOT,
           TOK_IDENTIFIER, TOK_NEWLINE, TOK_SELF, TOK_ARROW, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("alex.Left::Root::score", TOK_IDENTIFIER, TOK_DOT, TOK_IDENTIFIER,
           TOK_SCOPE, TOK_IDENTIFIER, TOK_SCOPE, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("ts->Parent::run()", TOK_SELF, TOK_ARROW, TOK_IDENTIFIER,
           TOK_SCOPE, TOK_IDENTIFIER, TOK_LPAREN, TOK_RPAREN, TOK_NEWLINE);
    TOKENS("cook update($player, $items) {}", TOK_COOK, TOK_IDENTIFIER,
           TOK_LPAREN, TOK_REF, TOK_IDENTIFIER, TOK_COMMA, TOK_REF, TOK_IDENTIFIER,
           TOK_RPAREN, TOK_LBRACE, TOK_RBRACE);
    TOKENS("club Gamer : meta public Player, protected Streamer {}",
           TOK_CLUB, TOK_IDENTIFIER, TOK_COLON, TOK_META, TOK_PUBLIC, TOK_IDENTIFIER,
           TOK_COMMA, TOK_PROTECTED, TOK_IDENTIFIER, TOK_LBRACE, TOK_RBRACE);
    TOKENS("club Player {\nprivate:\nlet score = 0\npublic:\n"
           "Player(initial) : score(initial) {}\n"
           "meta cook get() {\nngl ts->score\n}\n"
           "cook set($value) remix {\nts->score = value\n}\n"
           "meta ~Player() {}\n}\n",
           TOK_CLUB, TOK_IDENTIFIER, TOK_LBRACE, TOK_PRIVATE, TOK_COLON, TOK_NEWLINE,
           TOK_LET, TOK_IDENTIFIER, TOK_ASSIGN, TOK_INT_LITERAL, TOK_NEWLINE,
           TOK_PUBLIC, TOK_COLON, TOK_NEWLINE, TOK_IDENTIFIER, TOK_LPAREN,
           TOK_IDENTIFIER, TOK_RPAREN, TOK_COLON, TOK_IDENTIFIER, TOK_LPAREN,
           TOK_IDENTIFIER, TOK_RPAREN, TOK_LBRACE, TOK_RBRACE, TOK_NEWLINE,
           TOK_META, TOK_COOK, TOK_IDENTIFIER, TOK_LPAREN, TOK_RPAREN, TOK_LBRACE,
           TOK_RETURN, TOK_SELF, TOK_ARROW, TOK_IDENTIFIER, TOK_NEWLINE, TOK_RBRACE,
           TOK_NEWLINE, TOK_COOK, TOK_IDENTIFIER, TOK_LPAREN, TOK_REF, TOK_IDENTIFIER,
           TOK_RPAREN, TOK_REMIX, TOK_LBRACE, TOK_SELF, TOK_ARROW, TOK_IDENTIFIER,
           TOK_ASSIGN, TOK_IDENTIFIER, TOK_NEWLINE, TOK_RBRACE, TOK_NEWLINE,
           TOK_META, TOK_NOT, TOK_IDENTIFIER, TOK_LPAREN, TOK_RPAREN, TOK_LBRACE,
           TOK_RBRACE, TOK_NEWLINE, TOK_RBRACE, TOK_NEWLINE);
    TOKENS("~nocap\n~Player() {}", TOK_NOT, TOK_TRUE, TOK_NEWLINE,
           TOK_NOT, TOK_IDENTIFIER, TOK_LPAREN, TOK_RPAREN, TOK_LBRACE, TOK_RBRACE);
    TOKENS("club Player :\npublic Parent\n{\nprotected:\n}\n",
           TOK_CLUB, TOK_IDENTIFIER, TOK_COLON, TOK_NEWLINE, TOK_PUBLIC,
           TOK_IDENTIFIER, TOK_NEWLINE, TOK_LBRACE, TOK_PROTECTED, TOK_COLON,
           TOK_NEWLINE, TOK_RBRACE, TOK_NEWLINE);
    TOKENS("f($\nplayer, ts\n->score)", TOK_IDENTIFIER, TOK_LPAREN, TOK_REF,
           TOK_IDENTIFIER, TOK_COMMA, TOK_SELF, TOK_ARROW, TOK_IDENTIFIER,
           TOK_RPAREN, TOK_NEWLINE);
    TOKENS("ts", TOK_SELF, TOK_NEWLINE);
    TOKENS("ts\n", TOK_SELF, TOK_NEWLINE);
    TOKENS("alex.", TOK_IDENTIFIER, TOK_DOT);
    TOKENS("ts->", TOK_SELF, TOK_ARROW);
    TOKENS("alex.Parent::", TOK_IDENTIFIER, TOK_DOT, TOK_IDENTIFIER, TOK_SCOPE);
    TOKENS("public:", TOK_PUBLIC, TOK_COLON);
    TOKENS("$", TOK_REF);
    TOKENS("club", TOK_CLUB);
    TOKENS("ts**line\nbreak**->score", TOK_SELF, TOK_NEWLINE, TOK_ARROW,
           TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("alex.**comment**score", TOK_IDENTIFIER, TOK_DOT, TOK_IDENTIFIER, TOK_NEWLINE);
    tokens("// club public private protected meta remix ts : . -> :: $\n"
           "** ~Player() ts->field $name **", NULL, 0);
    payload("\"club public private protected meta remix ts : . -> :: $\"",
            TOK_TEXT_LITERAL, "club public private protected meta remix ts : . -> :: $");
    payload("'ts->field \\: $player'", TOK_TEXT_LITERAL, "ts->field \n $player");
    TOKENS("score = 3.14\nalex.score = 1.5e-3", TOK_IDENTIFIER, TOK_ASSIGN,
           TOK_FLOAT_LITERAL, TOK_NEWLINE, TOK_IDENTIFIER, TOK_DOT,
           TOK_IDENTIFIER, TOK_ASSIGN, TOK_FLOAT_LITERAL, TOK_NEWLINE);
    TOKENS("(3.14).field", TOK_LPAREN, TOK_FLOAT_LITERAL, TOK_RPAREN,
           TOK_DOT, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("list[0].field", TOK_IDENTIFIER, TOK_LBRACKET, TOK_INT_LITERAL,
           TOK_RBRACKET, TOK_DOT, TOK_IDENTIFIER, TOK_NEWLINE);
    /* Preserve malformed-number recovery: a dot in a numeric-looking run
     * must not turn .5, 5., numeric suffixes or repeated dots into valid input. */
    invalid_bytes("3.14.field", 10, "malformed number", 1, 1);
    invalid_bytes("42.field", 8, "malformed number", 1, 1);
    invalid_bytes("ts->score = .5", 14, "malformed number", 1, 13);
}

static void oop_locations(void)
{
    const char *source = "ts->Parent::field\r\npublic:\r\n$player";
    const int expected[] = {TOK_SELF, TOK_ARROW, TOK_IDENTIFIER, TOK_SCOPE,
        TOK_IDENTIFIER, TOK_NEWLINE, TOK_PUBLIC, TOK_COLON, TOK_NEWLINE,
        TOK_REF, TOK_IDENTIFIER, TOK_NEWLINE};
    const ZppLocation spans[] = {
        {1,1,1,3}, {1,3,1,5}, {1,5,1,11}, {1,11,1,13}, {1,13,1,18},
        {1,18,2,1}, {2,1,2,7}, {2,7,2,8}, {2,8,3,1},
        {3,1,3,2}, {3,2,3,8}, {3,8,3,8}
    };
    Fixture f;
    start(&f, source, strlen(source));
    ZPP_STYPE value = {0};
    ZppLocation loc;
    for (size_t i = 0; i < sizeof(expected) / sizeof(*expected); ++i) {
        CHECK(zpp_lex(&value, &loc, f.scanner) == expected[i]);
        CHECK(strcmp(zpp_token_name(expected[i]), "UNKNOWN_TOKEN") != 0);
        CHECK(loc.first_line == spans[i].first_line);
        CHECK(loc.first_column == spans[i].first_column);
        CHECK(loc.last_line == spans[i].last_line);
        CHECK(loc.last_column == spans[i].last_column);
        if (zpp_token_has_text(expected[i])) zpp_text_dispose(&value.text);
    }
    CHECK(zpp_lex(&value, &loc, f.scanner) == 0);
    CHECK(!f.context.failed);
    finish(&f);
    ++cases;
}

int main(void)
{
    TOKENS("let cook ngl iyk yk iyak ydk grind bet in ick ship",
           TOK_LET, TOK_COOK, TOK_RETURN, TOK_IF, TOK_THEN, TOK_ELSE_IF,
           TOK_ELSE, TOK_WHILE, TOK_FOR, TOK_IN, TOK_BREAK, TOK_CONTINUE, TOK_NEWLINE);
    TOKENS("nocap cap green_flag red_flag ghost", TOK_TRUE, TOK_FALSE,
           TOK_GREEN_FLAG, TOK_RED_FLAG, TOK_NULL, TOK_NEWLINE);
    TOKENS("spill tea range int", TOK_IDENTIFIER, TOK_IDENTIFIER,
           TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("Cook cooker iyk2 green_flagged _count user_name x2",
           TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_IDENTIFIER,
           TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("match case default float receipts mut true false", TOK_IDENTIFIER,
           TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_IDENTIFIER,
           TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("+ - * / % == != < <= > >= ++ || ~ = += -= *= /= %=",
           TOK_PLUS, TOK_MINUS, TOK_STAR, TOK_SLASH, TOK_PERCENT,
           TOK_EQ, TOK_NE, TOK_LT, TOK_LE, TOK_GT, TOK_GE, TOK_AND, TOK_OR, TOK_NOT,
           TOK_ASSIGN, TOK_ADD_ASSIGN, TOK_SUB_ASSIGN, TOK_MUL_ASSIGN,
           TOK_DIV_ASSIGN, TOK_MOD_ASSIGN);
    TOKENS("(){}[],", TOK_LPAREN, TOK_RPAREN, TOK_LBRACE, TOK_RBRACE,
           TOK_LBRACKET, TOK_RBRACKET, TOK_COMMA);
    TOKENS("-42 1.5e-3 0xFe+2 0b01-2", TOK_MINUS, TOK_INT_LITERAL,
           TOK_FLOAT_LITERAL, TOK_INT_LITERAL, TOK_PLUS, TOK_INT_LITERAL,
           TOK_INT_LITERAL, TOK_MINUS, TOK_INT_LITERAL, TOK_NEWLINE);

    const char *integers[] = {"0", "42", "0123", "0b1010", "0xFF", "0xdead",
                              "9999999999999999999999999999999999999999"};
    for (size_t i = 0; i < sizeof(integers) / sizeof(*integers); ++i)
        payload(integers[i], TOK_INT_LITERAL, integers[i]);
    const char *floats[] = {"3.14", "1.5e3", "1.5e-3", "1E+6", "1e3", "1e9999"};
    for (size_t i = 0; i < sizeof(floats) / sizeof(*floats); ++i)
        payload(floats[i], TOK_FLOAT_LITERAL, floats[i]);
    payload("user_name2", TOK_IDENTIFIER, "user_name2");
    payload("\"\"", TOK_TEXT_LITERAL, "");
    payload("''", TOK_TEXT_LITERAL, "");
    payload("'A'", TOK_TEXT_LITERAL, "A");
    payload("\"it's fine\"", TOK_TEXT_LITERAL, "it's fine");
    payload("'say \"hi\"'", TOK_TEXT_LITERAL, "say \"hi\"");
    payload("\"a\\:b\\;c\\\\d\\\"e\\'f\"", TOK_TEXT_LITERAL, "a\nb\tc\\d\"e'f");
    payload("'a\\:b\\;c\\\\d\\\"e\\'f'", TOK_TEXT_LITERAL, "a\nb\tc\\d\"e'f");
    payload("\"// ** ( [ ] ) ;\"", TOK_TEXT_LITERAL, "// ** ( [ ] ) ;");
    payload("\"red_flag\"", TOK_TEXT_LITERAL, "red_flag");
    payload("\"caf\xc3\xa9\"", TOK_TEXT_LITERAL, "caf\xc3\xa9");

    tokens("", NULL, 0);
    tokens(" \t\r\n\n", NULL, 0);
    tokens("// only a comment", NULL, 0);
    tokens("** block\r\n\" quote // comment **\n", NULL, 0);
    tokens("****", NULL, 0);
    TOKENS("a // hello", TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("a\n\n// comment\n b", TOK_IDENTIFIER, TOK_NEWLINE, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("a**comment**b", TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("a**comment\nnext**b", TOK_IDENTIFIER, TOK_NEWLINE, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("a**\n\n\n**\nb", TOK_IDENTIFIER, TOK_NEWLINE, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("(a**\n**b)", TOK_LPAREN, TOK_IDENTIFIER, TOK_IDENTIFIER, TOK_RPAREN, TOK_NEWLINE);
    TOKENS("(a\n[\nb\n]\n)", TOK_LPAREN, TOK_IDENTIFIER, TOK_LBRACKET,
           TOK_IDENTIFIER, TOK_RBRACKET, TOK_RPAREN, TOK_NEWLINE);
    TOKENS("{\na\nb\n}", TOK_LBRACE, TOK_IDENTIFIER, TOK_NEWLINE,
           TOK_IDENTIFIER, TOK_NEWLINE, TOK_RBRACE);
    TOKENS("{a}", TOK_LBRACE, TOK_IDENTIFIER, TOK_RBRACE);
    TOKENS("{}\n\n{}", TOK_LBRACE, TOK_RBRACE, TOK_NEWLINE, TOK_LBRACE, TOK_RBRACE);
    TOKENS("iyk\n(nocap)\nyk\n{tea()}\nydk\n{}",
           TOK_IF, TOK_NEWLINE, TOK_LPAREN, TOK_TRUE, TOK_RPAREN, TOK_NEWLINE,
           TOK_THEN, TOK_NEWLINE, TOK_LBRACE, TOK_IDENTIFIER, TOK_LPAREN,
           TOK_RPAREN, TOK_RBRACE, TOK_NEWLINE, TOK_ELSE, TOK_NEWLINE, TOK_LBRACE, TOK_RBRACE);
    TOKENS("a\rb\r\nc\nd", TOK_IDENTIFIER, TOK_NEWLINE, TOK_IDENTIFIER,
           TOK_NEWLINE, TOK_IDENTIFIER, TOK_NEWLINE, TOK_IDENTIFIER, TOK_NEWLINE);
    TOKENS("(a", TOK_LPAREN, TOK_IDENTIFIER); /* Parser must reject unmatched delimiters. */
    TOKENS("[a", TOK_LBRACKET, TOK_IDENTIFIER);
    TOKENS("{a", TOK_LBRACE, TOK_IDENTIFIER);
    TOKENS("a +", TOK_IDENTIFIER, TOK_PLUS); /* No synthetic NL after an operator. */
    TOKENS("[42, 'x', nocap, ghost,]", TOK_LBRACKET, TOK_INT_LITERAL, TOK_COMMA,
           TOK_TEXT_LITERAL, TOK_COMMA, TOK_TRUE, TOK_COMMA, TOK_NULL,
           TOK_COMMA, TOK_RBRACKET, TOK_NEWLINE);

    const char *bad_numbers[] = {"1_000", "0b10_01", "0xFF_A0", "2score", "0b102",
        "0xFG", "0x", "0b", "1e", "1e+", "1e-", "1e+foo", "1.5e-3bad",
        ".5", "5.", "1.2.3", "0B10", "0XFF", "42u", "3.0f", "1e2.3"};
    for (size_t i = 0; i < sizeof(bad_numbers) / sizeof(*bad_numbers); ++i)
        invalid_bytes(bad_numbers[i], strlen(bad_numbers[i]), "malformed number", 1, 1);
    const char *unknown[] = {";", "@", "!", "&", "|", "\\", "\xc3\xa9"};
    for (size_t i = 0; i < sizeof(unknown) / sizeof(*unknown); ++i)
        invalid_bytes(unknown[i], strlen(unknown[i]), i == 0 ? "semicolons" : "unrecognized", 1, 1);
    invalid_bytes("\"\\n\"", 4, "unsupported escape", 1, 2);
    invalid_bytes("'\\t'", 4, "unsupported escape", 1, 2);
    invalid_bytes("\"\\q\"", 4, "unsupported escape", 1, 2);
    invalid_bytes("'oops", 5, "unterminated string", 1, 1);
    invalid_bytes("\"x\ny\"", 5, "unterminated string", 1, 1);
    invalid_bytes("\"x\\\r\ny\"", 7, "unterminated string", 1, 1);
    invalid_bytes("\"x\\", 3, "unfinished escape", 1, 3);
    invalid_bytes("\n ** not closed", 15, "unterminated block comment", 2, 2);
    invalid_bytes("x**\n", 4, "unterminated block comment", 1, 2);
    invalid_bytes("a\0b", 3, "NUL byte", 1, 2);
    invalid_bytes("\"a\0b\"", 5, "NUL byte", 1, 3);
    invalid_bytes("//a\0", 4, "NUL byte", 1, 4);
    invalid_bytes("**a\0**", 6, "NUL byte", 1, 4);
    locations();
    independent_scanners();
    large_string();
    file_buffer_boundaries();
    oop_tokens();
    oop_locations();
    printf("PASS: %zu lexer cases\n", cases);
    return 0;
}
