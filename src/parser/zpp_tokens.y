/* Token contract only: this is NOT the Z++ language grammar.
 * Bison generates zpp_parser.h for the independent lexer milestone.
 * The placeholder parser C file is not compiled or used. Replace the empty
 * start rule with the real grammar when implementing the parser. */
%require "3.0"
%define api.pure full
%define api.prefix {zpp_}
%define api.location.type {ZppLocation}
%locations

%code requires {
#include "zpp/lexer_types.h"
}

%union {
    ZppText text;
}

%token TOK_LET TOK_COOK TOK_RETURN TOK_IF TOK_THEN TOK_ELSE_IF TOK_ELSE
%token TOK_WHILE TOK_FOR TOK_IN TOK_BREAK TOK_CONTINUE
%token TOK_TRUE TOK_FALSE TOK_GREEN_FLAG TOK_RED_FLAG TOK_NULL
%token <text> TOK_IDENTIFIER TOK_INT_LITERAL TOK_FLOAT_LITERAL TOK_TEXT_LITERAL
%token TOK_PLUS TOK_MINUS TOK_STAR TOK_SLASH TOK_PERCENT
%token TOK_EQ TOK_NE TOK_LT TOK_LE TOK_GT TOK_GE
%token TOK_AND TOK_OR TOK_NOT
%token TOK_ASSIGN TOK_ADD_ASSIGN TOK_SUB_ASSIGN TOK_MUL_ASSIGN
%token TOK_DIV_ASSIGN TOK_MOD_ASSIGN
%token TOK_LPAREN TOK_RPAREN TOK_LBRACE TOK_RBRACE
%token TOK_LBRACKET TOK_RBRACKET TOK_COMMA TOK_NEWLINE
%token TOK_CLUB TOK_PUBLIC TOK_PRIVATE TOK_PROTECTED TOK_META TOK_REMIX TOK_SELF
%token TOK_COLON TOK_DOT TOK_ARROW TOK_SCOPE TOK_REF

%destructor { zpp_text_dispose(&$$); } <text>

%%
token_contract_only: %empty;
%%
