/* Z++ lexer for the final project. Roll: 2207003.
 *
 * This is the previously submitted keyword detector, changed so that every
 * rule RETURNS a token to the Bison parser instead of printing a message.
 * The token names (TOK_LET, TOK_IF, ...) come from 2207003.tab.h, which
 * Bison generates from 2207003.y with the -d option.
 *
 * Values sent to the parser through yylval:
 *   identifier -> yylval.sval (copied name)
 *   integer    -> yylval.ival (0b binary and 0x hex are converted here)
 *   float      -> yylval.fval
 *   text       -> yylval.sval (escapes such as \: are already decoded)
 * The line of each token is sent through yylloc.first_line.
 *
 * Build (see README.md):
 *   bison -d 2207003.y
 *   flex 2207003.l
 *   gcc -std=c11 2207003.tab.c lex.yy.c -o 2207003 -lm
 */
%option noyywrap nounput noinput nodefault never-interactive nounistd
%x BLOCK_COMMENT DOUBLE_TEXT SINGLE_TEXT

%{
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "2207003.tab.h"

/* Defined in 2207003.y: prints "LEXICAL ERROR - LINE n - msg" and stops. */
_Noreturn void report_error(const char *kind, int line, const char *message);
char *copy_text(const char *s);   /* like strdup, defined in 2207003.y */

static int line_number = 1, token_line = 1, opening_line = 1;
static int parens, brackets, braces;
static int line_has_token, can_end_statement;

/* Buffer that collects the decoded characters of a text literal. */
static char *text_buf;
static size_t text_len, text_cap;

static void update_line(const char *text, size_t length);
static int token(int kind);
static int newline_is_significant(void);
static void text_start(void);
static void text_add(char c);
static long long convert_integer(const char *spelling);

#define YY_USER_ACTION update_line(yytext, (size_t)yyleng);
#define FAIL(message) report_error("LEXICAL ERROR", token_line, message)
%}

DIGIT       [0-9]
IDENTIFIER  [A-Za-z_][A-Za-z0-9_]*
NEWLINE     (\r\n|\r|\n)
EXPONENT    [eE][+-]?{DIGIT}+
FLOAT       ({DIGIT}+\.{DIGIT}+({EXPONENT})?|{DIGIT}+{EXPONENT})
INTEGER     (0b[01]+|0x[0-9A-Fa-f]+|{DIGIT}+)
BAD_NUMBER  ({DIGIT}[A-Za-z0-9_.]*|\.{DIGIT}[A-Za-z0-9_.]*|{DIGIT}+(\.{DIGIT}*)?[eE][+-][A-Za-z0-9_.]*)

%%
[ \t\f\v]+                 { /* Skip whitespace. */ }
{NEWLINE}                   { if (newline_is_significant()) return token(TOK_NEWLINE); }
"//"[^\r\n\x00]*           { /* Line comment: ignored. */ }
"**"                        { opening_line = token_line; BEGIN(BLOCK_COMMENT); }
<BLOCK_COMMENT>"**"         { BEGIN(INITIAL); }
<BLOCK_COMMENT>{NEWLINE}    { if (newline_is_significant()) return token(TOK_NEWLINE); }
<BLOCK_COMMENT>[^*\r\n\x00]+ { /* Skip comment contents. */ }
<BLOCK_COMMENT>"*"          { /* A single star does not close a comment. */ }
<BLOCK_COMMENT><<EOF>>      { report_error("LEXICAL ERROR", opening_line, "unterminated block comment"); }

\"                          { opening_line = token_line; text_start(); BEGIN(DOUBLE_TEXT); }
\'                          { opening_line = token_line; text_start(); BEGIN(SINGLE_TEXT); }
<DOUBLE_TEXT>[^"\\\r\n\x00]+ |
<SINGLE_TEXT>[^'\\\r\n\x00]+ { for (int i = 0; i < yyleng; ++i) text_add(yytext[i]); }
<DOUBLE_TEXT>\"             |
<SINGLE_TEXT>\'             {
    BEGIN(INITIAL);
    yylval.sval = text_buf;           /* The parser now owns this string. */
    text_buf = NULL;
    yylloc.first_line = opening_line;
    token_line = opening_line;
    return token(TOK_TEXT_LITERAL);
}
<DOUBLE_TEXT,SINGLE_TEXT>\\:  { text_add('\n'); }
<DOUBLE_TEXT,SINGLE_TEXT>\\;  { text_add('\t'); }
<DOUBLE_TEXT,SINGLE_TEXT>\\\\ { text_add('\\'); }
<DOUBLE_TEXT,SINGLE_TEXT>\\\" { text_add('"'); }
<DOUBLE_TEXT,SINGLE_TEXT>\\\' { text_add('\''); }
<DOUBLE_TEXT,SINGLE_TEXT>\\[^\r\n\x00] { FAIL("unsupported string escape (use \\: \\; \\\\ \\\" \\')"); }
<DOUBLE_TEXT,SINGLE_TEXT>\\?{NEWLINE} { report_error("LEXICAL ERROR", opening_line, "string must close on the same line"); }
<DOUBLE_TEXT,SINGLE_TEXT>\\ { FAIL("unfinished string escape"); }
<DOUBLE_TEXT,SINGLE_TEXT><<EOF>> { report_error("LEXICAL ERROR", opening_line, "unterminated string"); }

"let"                       { return token(TOK_LET); }
"cook"                      { return token(TOK_COOK); }
"ngl"                       { return token(TOK_RETURN); }
"iyk"                       { return token(TOK_IF); }
"yk"                        { return token(TOK_THEN); }
"iyak"                      { return token(TOK_ELSE_IF); }
"ydk"                       { return token(TOK_ELSE); }
"grind"                     { return token(TOK_WHILE); }
"bet"                       { return token(TOK_FOR); }
"in"                        { return token(TOK_IN); }
"ick"                       { return token(TOK_BREAK); }
"ship"                      { return token(TOK_CONTINUE); }
"nocap"                     { return token(TOK_TRUE); }
"cap"                       { return token(TOK_FALSE); }
"green_flag"                { return token(TOK_GREEN_FLAG); }
"red_flag"                  { return token(TOK_RED_FLAG); }
"ghost"                     { return token(TOK_NULL); }
"club"                      { return token(TOK_CLUB); }
"public"                    { return token(TOK_PUBLIC); }
"private"                   { return token(TOK_PRIVATE); }
"protected"                 { return token(TOK_PROTECTED); }
"meta"                      { return token(TOK_META); }
"remix"                     { return token(TOK_REMIX); }
"ts"                        { return token(TOK_SELF); }
"gain"                      { return token(TOK_PLUS); }
"lose"                      { return token(TOK_MINUS); }
"scale"                     { return token(TOK_STAR); }
"ratio"                     { return token(TOK_SLASH); }
"crumbs"                    { return token(TOK_PERCENT); }
"twins"                     { return token(TOK_EQ); }
"nottwins"                  { return token(TOK_NE); }
"under"                     { return token(TOK_LT); }
"under_eq"                  { return token(TOK_LE); }
"over"                      { return token(TOK_GT); }
"over_eq"                   { return token(TOK_GE); }
"be"                        { return token(TOK_ASSIGN); }
"gainup"                    { return token(TOK_ADD_ASSIGN); }
"loseup"                    { return token(TOK_SUB_ASSIGN); }
"scaleup"                   { return token(TOK_MUL_ASSIGN); }
"ratioup"                   { return token(TOK_DIV_ASSIGN); }
"crumbsup"                  { return token(TOK_MOD_ASSIGN); }

{FLOAT}                     {
    errno = 0;
    yylval.fval = strtod(yytext, NULL);
    if (errno == ERANGE) FAIL("float literal is out of range");
    return token(TOK_FLOAT_LITERAL);
}
{INTEGER}                   { yylval.ival = convert_integer(yytext); return token(TOK_INT_LITERAL); }
{BAD_NUMBER}                { FAIL("malformed number; underscores and numeric suffixes are not allowed"); }
{IDENTIFIER}                { yylval.sval = copy_text(yytext); return token(TOK_IDENTIFIER); }

"^^"                        { return token(TOK_AND); }
"||"                        { return token(TOK_OR); }
"~"                         { return token(TOK_NOT); }
"->"                        { return token(TOK_ARROW); }
"::"                        { return token(TOK_SCOPE); }
"-"                         { return token(TOK_NEGATE); }
("++"|"=="|"!="|"<="|">="|"+="|"-="|"*="|"/="|"%="|"+"|"*"|"/"|"%"|"<"|">"|"=") {
    FAIL("legacy operator is not supported; use the Z++ word operators and ^^ for AND");
}
"("                         { ++parens; return token(TOK_LPAREN); }
")"                         { if (parens) --parens; return token(TOK_RPAREN); }
"["                         { ++brackets; return token(TOK_LBRACKET); }
"]"                         { if (brackets) --brackets; return token(TOK_RBRACKET); }
"{"                         { ++braces; return token(TOK_LBRACE); }
"}"                         { if (braces) --braces; return token(TOK_RBRACE); }
","                         { return token(TOK_COMMA); }
":"                         { return token(TOK_COLON); }
"."                         { return token(TOK_DOT); }
"$"                         { return token(TOK_REF); }
";"                         { FAIL("semicolons are not supported in Z++"); }
<*>\x00                     { FAIL("NUL byte is not allowed"); }
.                           { FAIL("unrecognized character"); }
<<EOF>>                     {
    /* A final statement without a trailing newline still gets one
     * synthetic newline, so the grammar can always end statements with
     * TOK_NEWLINE. The next call returns 0 (end of input). */
    if (can_end_statement && !parens && !brackets) {
        yylloc.first_line = line_number;
        return token(TOK_NEWLINE);
    }
    return 0;
}
%%

/* Count physical lines; remember the line where the current token starts. */
static void update_line(const char *text, size_t length)
{
    token_line = line_number;
    yylloc.first_line = token_line;
    for (size_t i = 0; i < length; ++i) {
        if (text[i] == '\r') {
            if (i + 1 < length && text[i + 1] == '\n') ++i;
            ++line_number;
        } else if (text[i] == '\n') {
            ++line_number;
        }
    }
}

/* Every token goes through here before it is returned to Bison.
 * It remembers whether the current line can end a statement. */
static int token(int kind)
{
    if (kind == TOK_NEWLINE) {
        line_has_token = can_end_statement = 0;
        return kind;
    }
    line_has_token = kind != TOK_LBRACE;
    switch (kind) {
    case TOK_IDENTIFIER: case TOK_INT_LITERAL: case TOK_FLOAT_LITERAL:
    case TOK_TEXT_LITERAL: case TOK_TRUE: case TOK_FALSE: case TOK_GREEN_FLAG:
    case TOK_RED_FLAG: case TOK_NULL: case TOK_RPAREN: case TOK_RBRACKET:
    case TOK_BREAK: case TOK_CONTINUE: case TOK_SELF:
        can_end_statement = 1;
        break;
    default:
        can_end_statement = 0;
    }
    return kind;
}

/* A newline ends a statement only when the line had a token and we are not
 * inside ( ) or [ ]. Blank lines and lines ending with { produce nothing. */
static int newline_is_significant(void)
{
    return !parens && !brackets && line_has_token;
}

static void text_start(void)
{
    text_cap = 32;
    text_len = 0;
    text_buf = malloc(text_cap);
    if (!text_buf) FAIL("out of memory");
    text_buf[0] = '\0';
}

static void text_add(char c)
{
    if (text_len + 1 >= text_cap) {
        text_cap *= 2;
        text_buf = realloc(text_buf, text_cap);
        if (!text_buf) FAIL("out of memory");
    }
    text_buf[text_len++] = c;
    text_buf[text_len] = '\0';
}

/* Decimal, 0b binary and 0x hexadecimal integer spellings. */
static long long convert_integer(const char *spelling)
{
    int base = 10;
    if (spelling[0] == '0' && spelling[1] == 'b') { base = 2; spelling += 2; }
    else if (spelling[0] == '0' && spelling[1] == 'x') { base = 16; spelling += 2; }
    errno = 0;
    long long value = strtoll(spelling, NULL, base);
    if (errno == ERANGE) FAIL("integer literal is too large");
    return value;
}
