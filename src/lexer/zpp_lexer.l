/* Z++ Flex lexer. See docs/LEXER.md for building and ownership rules. */
%top{
#include "zpp_parser.h"
#define YYSTYPE ZPP_STYPE
#define YYLTYPE ZPP_LTYPE
}

%option reentrant bison-bridge bison-locations
%option noyywrap nounput noinput nodefault never-interactive nounistd
%option prefix="zpp_"
%option extra-type="ZppLexerContext *"

%x BLOCK_COMMENT DOUBLE_TEXT SINGLE_TEXT

%{
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static void advance_location(ZppLexerContext *, ZppLocation *, const char *, size_t);
static int fail_lexing(ZppLexerContext *, ZppLocation, const char *);
static int emit_token(ZppLexerContext *, int);
static int emit_newline(ZppLexerContext *);
static int copy_payload(ZppLexerContext *, ZppText *, const char *, size_t, ZppLocation);
static int append_text(ZppLexerContext *, const char *, size_t, ZppLocation);
static ZppLocation from_opening(ZppLexerContext *, ZppLocation);
static ZppLocation current_location(const ZppLexerContext *);

#define YY_USER_ACTION advance_location(yyextra, yylloc, yytext, (size_t)yyleng);
#define EMIT(token) return emit_token(yyextra, (token))
#define FAIL(message) return fail_lexing(yyextra, *yylloc, (message))
#define PAYLOAD(token) do { \
    if (!copy_payload(yyextra, &yylval->text, yytext, (size_t)yyleng, *yylloc)) \
        return ZPP_error; \
    EMIT(token); \
} while (0)
%}

DIGIT       [0-9]
IDENTIFIER  [A-Za-z_][A-Za-z0-9_]*
NEWLINE     (\r\n|\r|\n)
EXPONENT    [eE][+-]?{DIGIT}+
FLOAT       ({DIGIT}+\.{DIGIT}+({EXPONENT})?|{DIGIT}+{EXPONENT})
INTEGER     (0b[01]+|0x[0-9A-Fa-f]+|{DIGIT}+)
BAD_NUMBER  ({DIGIT}[A-Za-z0-9_.]*|\.{DIGIT}[A-Za-z0-9_.]*|{DIGIT}+(\.{DIGIT}*)?[eE][+-][A-Za-z0-9_.]*)

%%
    /* A lexical error is terminal for this source; never resume damaged text. */
    if (yyextra->failed) return 0;

[ \t\f\v]+                 { /* Whitespace still advances the source location. */ }
{NEWLINE}                   { if (emit_newline(yyextra)) return TOK_NEWLINE; }
"//"[^\r\n\x00]*           { /* Leave the physical newline for the rule above. */ }
"**"                        { yyextra->opening_location = *yylloc; BEGIN(BLOCK_COMMENT); }

<BLOCK_COMMENT>"**"         { BEGIN(INITIAL); }
<BLOCK_COMMENT>{NEWLINE}    { if (emit_newline(yyextra)) return TOK_NEWLINE; }
<BLOCK_COMMENT>[^*\r\n\x00]+ { /* Quotes and // have no meaning in this state. */ }
<BLOCK_COMMENT>"*"          { /* A single star is comment content. */ }
<BLOCK_COMMENT><<EOF>>      {
    *yylloc = from_opening(yyextra, current_location(yyextra));
    FAIL("unterminated block comment; close it with **");
}

\"                          { yyextra->opening_location = *yylloc; BEGIN(DOUBLE_TEXT); }
\'                          { yyextra->opening_location = *yylloc; BEGIN(SINGLE_TEXT); }
<DOUBLE_TEXT>[^"\\\r\n\x00]+ |
<SINGLE_TEXT>[^'\\\r\n\x00]+ {
    if (!append_text(yyextra, yytext, (size_t)yyleng, *yylloc)) return ZPP_error;
}
<DOUBLE_TEXT>\"             |
<SINGLE_TEXT>\'             {
    /* Append zero bytes to allocate storage for an empty string as well. */
    if (!append_text(yyextra, "", 0, *yylloc)) return ZPP_error;
    yylval->text.data = yyextra->string_data;
    yylval->text.length = yyextra->string_length;
    yyextra->string_data = NULL;
    yyextra->string_length = yyextra->string_capacity = 0;
    *yylloc = from_opening(yyextra, *yylloc);
    BEGIN(INITIAL);
    EMIT(TOK_TEXT_LITERAL);
}
<DOUBLE_TEXT,SINGLE_TEXT>\\[:;\\"'] {
    char decoded = yytext[1];
    if (decoded == ':') decoded = '\n';
    else if (decoded == ';') decoded = '\t';
    if (!append_text(yyextra, &decoded, 1, *yylloc)) return ZPP_error;
}
<DOUBLE_TEXT,SINGLE_TEXT>\\[^\r\n\x00] {
    FAIL("unsupported escape; use \\: (newline), \\; (tab), \\\\, \\\" or \\'");
}
<DOUBLE_TEXT,SINGLE_TEXT>\\?{NEWLINE} {
    *yylloc = from_opening(yyextra, *yylloc);
    FAIL("unterminated string; close it on the same line and use \\: for a newline");
}
<DOUBLE_TEXT,SINGLE_TEXT>\\ {
    FAIL("unfinished escape at end of string");
}
<DOUBLE_TEXT,SINGLE_TEXT><<EOF>> {
    *yylloc = from_opening(yyextra, current_location(yyextra));
    FAIL("unterminated string at end of input");
}

"let"                       { EMIT(TOK_LET); }
"cook"                      { EMIT(TOK_COOK); }
"ngl"                       { EMIT(TOK_RETURN); }
"iyk"                       { EMIT(TOK_IF); }
"yk"                        { EMIT(TOK_THEN); }
"iyak"                      { EMIT(TOK_ELSE_IF); }
"ydk"                       { EMIT(TOK_ELSE); }
"grind"                     { EMIT(TOK_WHILE); }
"bet"                       { EMIT(TOK_FOR); }
"in"                        { EMIT(TOK_IN); }
"ick"                       { EMIT(TOK_BREAK); }
"ship"                      { EMIT(TOK_CONTINUE); }
"nocap"                     { EMIT(TOK_TRUE); }
"cap"                       { EMIT(TOK_FALSE); }
"green_flag"                { EMIT(TOK_GREEN_FLAG); }
"red_flag"                  { EMIT(TOK_RED_FLAG); }
"ghost"                     { EMIT(TOK_NULL); }
"club"                      { EMIT(TOK_CLUB); }
"public"                    { EMIT(TOK_PUBLIC); }
"private"                   { EMIT(TOK_PRIVATE); }
"protected"                 { EMIT(TOK_PROTECTED); }
"meta"                      { EMIT(TOK_META); }
"remix"                     { EMIT(TOK_REMIX); }
"ts"                        { EMIT(TOK_SELF); }

{FLOAT}                     { PAYLOAD(TOK_FLOAT_LITERAL); }
{INTEGER}                   { PAYLOAD(TOK_INT_LITERAL); }
{BAD_NUMBER}                { FAIL("malformed number; check digits, base, exponent and remove underscores"); }
{IDENTIFIER}                { PAYLOAD(TOK_IDENTIFIER); }

"++"                        { EMIT(TOK_AND); }
"||"                        { EMIT(TOK_OR); }
"~"                         { EMIT(TOK_NOT); }
"->"                        { EMIT(TOK_ARROW); }
"::"                        { EMIT(TOK_SCOPE); }
"=="                        { EMIT(TOK_EQ); }
"!="                        { EMIT(TOK_NE); }
"<="                        { EMIT(TOK_LE); }
">="                        { EMIT(TOK_GE); }
"+="                        { EMIT(TOK_ADD_ASSIGN); }
"-="                        { EMIT(TOK_SUB_ASSIGN); }
"*="                        { EMIT(TOK_MUL_ASSIGN); }
"/="                        { EMIT(TOK_DIV_ASSIGN); }
"%="                        { EMIT(TOK_MOD_ASSIGN); }
"+"                         { EMIT(TOK_PLUS); }
"-"                         { EMIT(TOK_MINUS); }
"*"                         { EMIT(TOK_STAR); }
"/"                         { EMIT(TOK_SLASH); }
"%"                         { EMIT(TOK_PERCENT); }
"<"                         { EMIT(TOK_LT); }
">"                         { EMIT(TOK_GT); }
"="                         { EMIT(TOK_ASSIGN); }

"("                         { ++yyextra->parens; EMIT(TOK_LPAREN); }
")"                         { if (yyextra->parens) --yyextra->parens; EMIT(TOK_RPAREN); }
"["                         { ++yyextra->brackets; EMIT(TOK_LBRACKET); }
"]"                         { if (yyextra->brackets) --yyextra->brackets; EMIT(TOK_RBRACKET); }
"{"                         { ++yyextra->braces; EMIT(TOK_LBRACE); }
"}"                         { if (yyextra->braces) --yyextra->braces; EMIT(TOK_RBRACE); }
","                         { EMIT(TOK_COMMA); }
":"                         { EMIT(TOK_COLON); }
"."                         { EMIT(TOK_DOT); }
"$"                         { EMIT(TOK_REF); }
";"                         { FAIL("semicolons are not supported; put statements on separate lines"); }
<*>\x00                     { FAIL("NUL byte is not allowed in source text"); }
.                           { FAIL("unrecognized character; use the documented Z++ tokens"); }

<<EOF>>                     {
    *yylloc = current_location(yyextra);
    /* Only a candidate terminator: the parser still validates completeness. */
    if (yyextra->can_end_statement && !yyextra->parens &&
        !yyextra->brackets && !yyextra->braces) {
        yyextra->can_end_statement = yyextra->line_has_token = 0;
        return TOK_NEWLINE;
    }
    return 0;
}
%%

void zpp_lexer_context_init(ZppLexerContext *context, const char *filename)
{
    memset(context, 0, sizeof(*context));
    context->filename = filename ? filename : "<input>";
    context->line = context->column = 1;
}

void zpp_lexer_context_dispose(ZppLexerContext *context)
{
    free(context->string_data);
    context->string_data = NULL;
    context->string_length = context->string_capacity = 0;
}

void zpp_text_dispose(ZppText *text)
{
    free(text->data);
    text->data = NULL;
    text->length = 0;
}

static ZppLocation current_location(const ZppLexerContext *context)
{
    ZppLocation loc = {context->line, context->column, context->line, context->column};
    return loc;
}

static void advance_location(ZppLexerContext *context, ZppLocation *loc,
                             const char *text, size_t length)
{
    *loc = current_location(context);
    for (size_t i = 0; i < length; ++i) {
        if (text[i] == '\r' || text[i] == '\n') {
            if (text[i] == '\r' && i + 1 < length && text[i + 1] == '\n') ++i;
            ++context->line;
            context->column = 1;
        } else if (text[i] == '\t') {
            context->column += 8 - (context->column - 1) % 8;
        } else {
            ++context->column;
        }
    }
    loc->last_line = context->line;
    loc->last_column = context->column;
}

static ZppLocation from_opening(ZppLexerContext *context, ZppLocation end)
{
    end.first_line = context->opening_location.first_line;
    end.first_column = context->opening_location.first_column;
    return end;
}

static int fail_lexing(ZppLexerContext *context, ZppLocation loc, const char *message)
{
    context->failed = 1;
    context->error_location = loc;
    context->error_message = message;
    zpp_lexer_context_dispose(context);
    return ZPP_error; /* Bison's existing error token, not a language keyword. */
}

static int emit_token(ZppLexerContext *context, int token)
{
    context->line_has_token = token != TOK_LBRACE;
    switch (token) {
    case TOK_IDENTIFIER: case TOK_INT_LITERAL: case TOK_FLOAT_LITERAL:
    case TOK_TEXT_LITERAL: case TOK_TRUE: case TOK_FALSE: case TOK_GREEN_FLAG:
    case TOK_RED_FLAG: case TOK_NULL: case TOK_RPAREN: case TOK_RBRACKET:
    case TOK_BREAK: case TOK_CONTINUE: case TOK_SELF:
        context->can_end_statement = 1;
        break;
    default:
        context->can_end_statement = 0;
    }
    return token;
}

static int emit_newline(ZppLexerContext *context)
{
    if (context->parens || context->brackets || !context->line_has_token) return 0;
    context->line_has_token = context->can_end_statement = 0;
    return 1;
}

static int copy_payload(ZppLexerContext *context, ZppText *value,
                        const char *text, size_t length, ZppLocation loc)
{
    value->data = length == SIZE_MAX ? NULL : malloc(length + 1);
    value->length = 0;
    if (!value->data) {
        fail_lexing(context, loc, "out of memory while copying a token");
        return 0;
    }
    memcpy(value->data, text, length);
    value->data[length] = '\0';
    value->length = length;
    return 1;
}

static int append_text(ZppLexerContext *context, const char *text,
                       size_t length, ZppLocation loc)
{
    if (length > SIZE_MAX - context->string_length - 1) {
        fail_lexing(context, loc, "string literal is too large");
        return 0;
    }
    size_t needed = context->string_length + length + 1;
    if (needed > context->string_capacity) {
        size_t capacity = context->string_capacity ? context->string_capacity : 64;
        while (capacity < needed) {
            if (capacity > SIZE_MAX / 2) { capacity = needed; break; }
            capacity *= 2;
        }
        char *grown = realloc(context->string_data, capacity);
        if (!grown) {
            fail_lexing(context, loc, "out of memory while decoding a string");
            return 0;
        }
        context->string_data = grown;
        context->string_capacity = capacity;
    }
    memcpy(context->string_data + context->string_length, text, length);
    context->string_length += length;
    context->string_data[context->string_length] = '\0';
    return 1;
}

int zpp_token_has_text(int token)
{
    return token == TOK_IDENTIFIER || token == TOK_INT_LITERAL ||
           token == TOK_FLOAT_LITERAL || token == TOK_TEXT_LITERAL;
}

const char *zpp_token_name(int token)
{
#define TOKEN_NAME(name) case name: return #name
    switch (token) {
    case 0: return "EOF";
    case ZPP_error: return "LEXICAL_ERROR";
    TOKEN_NAME(TOK_LET); TOKEN_NAME(TOK_COOK); TOKEN_NAME(TOK_RETURN);
    TOKEN_NAME(TOK_IF); TOKEN_NAME(TOK_THEN); TOKEN_NAME(TOK_ELSE_IF); TOKEN_NAME(TOK_ELSE);
    TOKEN_NAME(TOK_WHILE); TOKEN_NAME(TOK_FOR); TOKEN_NAME(TOK_IN);
    TOKEN_NAME(TOK_BREAK); TOKEN_NAME(TOK_CONTINUE);
    TOKEN_NAME(TOK_TRUE); TOKEN_NAME(TOK_FALSE); TOKEN_NAME(TOK_GREEN_FLAG);
    TOKEN_NAME(TOK_RED_FLAG); TOKEN_NAME(TOK_NULL);
    TOKEN_NAME(TOK_IDENTIFIER); TOKEN_NAME(TOK_INT_LITERAL);
    TOKEN_NAME(TOK_FLOAT_LITERAL); TOKEN_NAME(TOK_TEXT_LITERAL);
    TOKEN_NAME(TOK_PLUS); TOKEN_NAME(TOK_MINUS); TOKEN_NAME(TOK_STAR);
    TOKEN_NAME(TOK_SLASH); TOKEN_NAME(TOK_PERCENT);
    TOKEN_NAME(TOK_EQ); TOKEN_NAME(TOK_NE); TOKEN_NAME(TOK_LT);
    TOKEN_NAME(TOK_LE); TOKEN_NAME(TOK_GT); TOKEN_NAME(TOK_GE);
    TOKEN_NAME(TOK_AND); TOKEN_NAME(TOK_OR); TOKEN_NAME(TOK_NOT);
    TOKEN_NAME(TOK_ASSIGN); TOKEN_NAME(TOK_ADD_ASSIGN); TOKEN_NAME(TOK_SUB_ASSIGN);
    TOKEN_NAME(TOK_MUL_ASSIGN); TOKEN_NAME(TOK_DIV_ASSIGN); TOKEN_NAME(TOK_MOD_ASSIGN);
    TOKEN_NAME(TOK_LPAREN); TOKEN_NAME(TOK_RPAREN); TOKEN_NAME(TOK_LBRACE);
    TOKEN_NAME(TOK_RBRACE); TOKEN_NAME(TOK_LBRACKET); TOKEN_NAME(TOK_RBRACKET);
    TOKEN_NAME(TOK_COMMA); TOKEN_NAME(TOK_NEWLINE);
    TOKEN_NAME(TOK_CLUB); TOKEN_NAME(TOK_PUBLIC); TOKEN_NAME(TOK_PRIVATE);
    TOKEN_NAME(TOK_PROTECTED); TOKEN_NAME(TOK_META); TOKEN_NAME(TOK_REMIX);
    TOKEN_NAME(TOK_SELF); TOKEN_NAME(TOK_COLON); TOKEN_NAME(TOK_DOT);
    TOKEN_NAME(TOK_ARROW); TOKEN_NAME(TOK_SCOPE); TOKEN_NAME(TOK_REF);
    default: return "UNKNOWN_TOKEN";
    }
#undef TOKEN_NAME
}
