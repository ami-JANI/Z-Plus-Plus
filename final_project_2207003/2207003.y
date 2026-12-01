/* Z++ parser and interpreter for the final project. Roll: 2207003.
 *
 * How it works (three steps):
 *   1. Flex (2207003.l) turns the source text into tokens.
 *   2. The Bison grammar below checks the tokens against the CFG. Each
 *      grammar action builds a small tree node (AST) for the construct it
 *      recognised, and checks the rules that are easy to check while
 *      parsing (for example: ngl only inside a function).
 *   3. After the whole program parsed without errors, run_program() walks
 *      the tree and executes it. tea(...) output goes to the output file
 *      (and is also shown on the console).
 *
 * Why build a tree instead of executing inside every action? Loops and
 * functions must run their body many times (or later, when called), but
 * Bison reads each token only once. A tree keeps the body so it can be
 * executed again.
 *
 * Usage: ./2207003 [input_file [output_file]]
 *        defaults: 2207003_input.txt and output.txt
 */
%{
#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int yylex(void);
void yyerror(const char *message);
_Noreturn void report_error(const char *kind, int line, const char *message);
char *copy_text(const char *s);
extern FILE *yyin;
%}

/* ------------------------------------------------------------------ */
/* Types shared with the lexer through 2207003.tab.h                    */
/* ------------------------------------------------------------------ */
%code requires {
typedef struct Node Node;
typedef struct NodeList NodeList;
}

%union {
    long long ival;     /* integer literal */
    double fval;        /* float literal */
    char *sval;         /* identifier name or decoded text */
    Node *node;         /* one AST node */
    NodeList *list;     /* list of AST nodes */
    int num;            /* small codes: operators, access levels, flags */
}

%locations
%define parse.error verbose

/* Tokens. The quoted alias is used in syntax error messages. */
%token TOK_LET "let" TOK_COOK "cook" TOK_RETURN "ngl"
%token TOK_IF "iyk" TOK_THEN "yk" TOK_ELSE_IF "iyak" TOK_ELSE "ydk"
%token TOK_WHILE "grind" TOK_FOR "bet" TOK_IN "in"
%token TOK_BREAK "ick" TOK_CONTINUE "ship"
%token TOK_TRUE "nocap" TOK_FALSE "cap"
%token TOK_GREEN_FLAG "green_flag" TOK_RED_FLAG "red_flag" TOK_NULL "ghost"
%token <sval> TOK_IDENTIFIER "identifier"
%token <ival> TOK_INT_LITERAL "integer"
%token <fval> TOK_FLOAT_LITERAL "float"
%token <sval> TOK_TEXT_LITERAL "text"
%token TOK_PLUS "gain" TOK_MINUS "lose" TOK_STAR "scale" TOK_SLASH "ratio"
%token TOK_PERCENT "crumbs"
%token TOK_EQ "twins" TOK_NE "nottwins" TOK_LT "under" TOK_LE "under_eq"
%token TOK_GT "over" TOK_GE "over_eq"
%token TOK_AND "^^" TOK_OR "||" TOK_NOT "~"
%token TOK_ASSIGN "be" TOK_ADD_ASSIGN "gainup" TOK_SUB_ASSIGN "loseup"
%token TOK_MUL_ASSIGN "scaleup" TOK_DIV_ASSIGN "ratioup" TOK_MOD_ASSIGN "crumbsup"
%token TOK_LPAREN "(" TOK_RPAREN ")" TOK_LBRACE "{" TOK_RBRACE "}"
%token TOK_LBRACKET "[" TOK_RBRACKET "]" TOK_COMMA "," TOK_NEWLINE "newline"
%token TOK_CLUB "club" TOK_PUBLIC "public" TOK_PRIVATE "private"
%token TOK_PROTECTED "protected" TOK_META "meta" TOK_REMIX "remix" TOK_SELF "ts"
%token TOK_COLON ":" TOK_DOT "." TOK_ARROW "->" TOK_SCOPE "::" TOK_REF "$"
%token TOK_NEGATE "-"

/* Precedence, lowest first. NOT binds tighter than comparisons, which bind
 * tighter than AND, which binds tighter than OR (approved Decision 35).
 * Comparisons are non-associative, so "a under b under c" is an error. */
%left TOK_OR
%left TOK_AND
%nonassoc TOK_EQ TOK_NE TOK_LT TOK_LE TOK_GT TOK_GE
%left TOK_PLUS TOK_MINUS
%left TOK_STAR TOK_SLASH TOK_PERCENT
%precedence TOK_NOT TOK_NEGATE UNARY

%type <node> top_item stmt simple_stmt compound_stmt block if_stmt else_part
%type <node> while_stmt for_stmt cond expr postfix primary param
%type <node> func_decl club_decl member parent init_item
%type <list> top_items stmts params param_list args arg_list
%type <list> members parents_opt parent_list init_opt init_list
%type <num> compound_op access access_opt meta_opt remix_opt ref_opt

%{
/* ================================================================== */
/* AST (abstract syntax tree)                                          */
/* ================================================================== */
enum Kind {
    /* expressions */
    N_INT, N_FLOAT, N_TEXT, N_BOOL, N_GHOST, N_LIST, N_NAME,
    N_BINARY, N_AND, N_OR, N_NOT, N_NEG, N_CALL, N_INDEX,
    N_MEMBER, N_QUALIFIED, N_ARROW, N_ARROW_QUALIFIED, N_ASSIGN_COND,
    /* statements */
    S_LET, S_ASSIGN, S_EXPR, S_IF, S_WHILE, S_FOR, S_BREAK, S_CONTINUE,
    S_RETURN, S_BLOCK,
    /* declarations */
    D_FUNC, D_CLUB, D_PARAM, D_PARENT, D_INIT,
    M_FIELD, M_METHOD, M_CTOR, M_DTOR
};

enum Access { ACC_PUBLIC, ACC_PROTECTED, ACC_PRIVATE };

struct NodeList { int count, cap; Node **items; };

struct Node {
    enum Kind kind;
    int line;
    int op;             /* operator token, or a flag such as is_ref */
    int access;         /* public/protected/private for club members */
    int is_meta, is_remix, overridable;
    long long ival;
    double fval;
    char *name;         /* variable/function/field name or text value */
    char *name2;        /* second name (qualified access Parent::name) */
    Node *a, *b, *c;    /* children */
    NodeList *list;     /* arguments, parameters, statements, members */
    NodeList *list2;    /* constructor initializer list, parent list */
    struct Club *club;  /* the club that declares this member */
};

static void *xmalloc(size_t size)
{
    void *p = calloc(1, size);
    if (!p) { fputs("out of memory\n", stderr); exit(3); }
    return p;
}

static Node *new_node(enum Kind kind, int line)
{
    Node *n = xmalloc(sizeof *n);
    n->kind = kind;
    n->line = line;
    return n;
}

/* strdup is not part of standard C11, so we use our own copy. */
char *copy_text(const char *s)
{
    char *p = xmalloc(strlen(s) + 1);
    strcpy(p, s);
    return p;
}

static NodeList *new_list(void) { return xmalloc(sizeof(NodeList)); }

static NodeList *list_add(NodeList *list, Node *item)
{
    if (list->count == list->cap) {
        list->cap = list->cap ? list->cap * 2 : 4;
        list->items = realloc(list->items, (size_t)list->cap * sizeof(Node *));
        if (!list->items) { fputs("out of memory\n", stderr); exit(3); }
    }
    list->items[list->count++] = item;
    return list;
}

static Node *binary(int op, Node *left, Node *right, int line)
{
    Node *n = new_node(N_BINARY, line);
    n->op = op; n->a = left; n->b = right;
    return n;
}

/* ================================================================== */
/* Checks done while parsing (semantic rules that need only context)   */
/* ================================================================== */
static Node *program_root;          /* filled by the start rule */
static int semantic_errors;
static int function_depth;          /* > 0 inside cook/constructor/destructor */
static int loop_depth;              /* > 0 inside grind/bet */
static int club_depth;              /* > 0 inside a club body */
static int current_access;          /* access label in effect in a club */

static FILE *output_file;
static int output_at_line_start = 1;    /* so error messages start on a new line */

static void semantic_error(int line, const char *fmt, ...)
{
    char message[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(message, sizeof message, fmt, ap);
    va_end(ap);
    fprintf(output_file, "SEMANTIC ERROR - LINE %d - %s\n", line, message);
    fprintf(stderr, "SEMANTIC ERROR - LINE %d - %s\n", line, message);
    ++semantic_errors;
}

static const char *builtin_names[] = {
    "spill", "tea", "range", "int", "aura", "good_vibes", "pow", "rootcheck",
    "lowkey", "highkey", "shout", "chill", "has_receipts", "vibecheck",
    "no_cap", "rank", "rank_down", "zam", "flip", "oneofone", "tally",
    "locate", "linkup", "breakdown", NULL
};

static int is_builtin(const char *name)
{
    for (int i = 0; builtin_names[i]; ++i)
        if (strcmp(builtin_names[i], name) == 0) return 1;
    return 0;
}

/* Built-in names are protected: they cannot be declared or assigned. */
static void check_not_builtin(const char *name, int line)
{
    if (is_builtin(name))
        semantic_error(line, "'%s' is a built-in name and cannot be redefined", name);
}

static int is_storage(Node *n);
%}

%%
/* ================================================================== */
/* GRAMMAR                                                             */
/* ================================================================== */

program
    : top_items                         { program_root = new_node(S_BLOCK, 1);
                                          program_root->list = $1; }
    ;

top_items
    : %empty                            { $$ = new_list(); }
    | top_items top_item                { $$ = list_add($1, $2); }
    ;

top_item
    : stmt
    | func_decl
    | club_decl
    ;

/* Optional newlines, used where the design allows a line break
 * (before "yk", before "{", between "}" and "iyak"/"ydk", ...). */
nls
    : %empty
    | nls TOK_NEWLINE
    ;

/* ---------------- Statements ---------------- */

stmts
    : %empty                            { $$ = new_list(); }
    | stmts stmt                        { $$ = list_add($1, $2); }
    ;

/* A simple statement ends with a newline. A compound statement ends with
 * its closing brace and swallows the newlines after it. */
stmt
    : simple_stmt TOK_NEWLINE           { $$ = $1; }
    | compound_stmt                     { $$ = $1; }
    ;

/* The last simple statement of a block may end at "}" (Decision 61). */
block
    : TOK_LBRACE stmts TOK_RBRACE       { $$ = new_node(S_BLOCK, @1.first_line); $$->list = $2; }
    | TOK_LBRACE stmts simple_stmt TOK_RBRACE
                                        { $$ = new_node(S_BLOCK, @1.first_line);
                                          $$->list = list_add($2, $3); }
    ;

simple_stmt
    : TOK_LET TOK_IDENTIFIER TOK_ASSIGN expr
        { check_not_builtin($2, @2.first_line);
          $$ = new_node(S_LET, @1.first_line); $$->name = $2; $$->a = $4; }
    | postfix TOK_ASSIGN expr
        { if (!is_storage($1)) semantic_error(@2.first_line, "left side of 'be' cannot be assigned");
          if ($1->kind == N_NAME) check_not_builtin($1->name, @1.first_line);
          $$ = new_node(S_ASSIGN, @2.first_line); $$->op = TOK_ASSIGN; $$->a = $1; $$->b = $3; }
    | postfix compound_op expr
        { if (!is_storage($1)) semantic_error(@2.first_line, "left side of a compound assignment cannot be assigned");
          if ($1->kind == N_NAME) check_not_builtin($1->name, @1.first_line);
          $$ = new_node(S_ASSIGN, @2.first_line); $$->op = $2; $$->a = $1; $$->b = $3; }
    | expr
        { $$ = new_node(S_EXPR, @1.first_line); $$->a = $1; }
    | TOK_RETURN expr
        { if (!function_depth) semantic_error(@1.first_line, "'ngl' can only be used inside a function");
          $$ = new_node(S_RETURN, @1.first_line); $$->a = $2; }
    | TOK_BREAK
        { if (!loop_depth) semantic_error(@1.first_line, "'ick' can only be used inside a loop");
          $$ = new_node(S_BREAK, @1.first_line); }
    | TOK_CONTINUE
        { if (!loop_depth) semantic_error(@1.first_line, "'ship' can only be used inside a loop");
          $$ = new_node(S_CONTINUE, @1.first_line); }
    ;

compound_op
    : TOK_ADD_ASSIGN  { $$ = TOK_PLUS; }
    | TOK_SUB_ASSIGN  { $$ = TOK_MINUS; }
    | TOK_MUL_ASSIGN  { $$ = TOK_STAR; }
    | TOK_DIV_ASSIGN  { $$ = TOK_SLASH; }
    | TOK_MOD_ASSIGN  { $$ = TOK_PERCENT; }
    ;

compound_stmt
    : if_stmt
    | while_stmt
    | for_stmt
    ;

/* iyk (cond) yk { ... } iyak (cond) yk { ... } ydk { ... } */
if_stmt
    : TOK_IF nls cond nls TOK_THEN nls block nls else_part
        { $$ = new_node(S_IF, @1.first_line); $$->a = $3; $$->b = $7; $$->c = $9; }
    ;

else_part
    : %empty                            { $$ = NULL; }
    | TOK_ELSE_IF nls cond nls TOK_THEN nls block nls else_part
        { $$ = new_node(S_IF, @1.first_line); $$->a = $3; $$->b = $7; $$->c = $9; }
    | TOK_ELSE nls block nls            { $$ = $3; }
    ;

/* A condition is a parenthesised expression, or an assignment whose value
 * is used as the condition (Decision 37): iyk (ready be nocap) yk {...} */
cond
    : TOK_LPAREN expr TOK_RPAREN        { $$ = $2; }
    | TOK_LPAREN TOK_IDENTIFIER TOK_ASSIGN expr TOK_RPAREN
        { check_not_builtin($2, @2.first_line);
          $$ = new_node(N_ASSIGN_COND, @2.first_line); $$->name = $2; $$->a = $4; }
    ;

loop_enter : %empty { ++loop_depth; } ;

/* grind (cond) { ... } */
while_stmt
    : TOK_WHILE loop_enter nls cond nls block nls
        { --loop_depth; $$ = new_node(S_WHILE, @1.first_line); $$->a = $4; $$->b = $6; }
    ;

/* bet (name in iterable) { ... } */
for_stmt
    : TOK_FOR loop_enter nls TOK_LPAREN TOK_IDENTIFIER TOK_IN expr TOK_RPAREN nls block nls
        { --loop_depth; check_not_builtin($5, @5.first_line);
          $$ = new_node(S_FOR, @1.first_line); $$->name = $5; $$->a = $7; $$->b = $10; }
    ;

/* ---------------- Functions ---------------- */

/* Entering a function body: Boolean spellings switch to green_flag/red_flag,
 * ngl becomes legal, and loops of the caller do not count. */
fn_enter : %empty { ++function_depth; $<num>$ = loop_depth; loop_depth = 0; } ;

func_decl
    : TOK_COOK TOK_IDENTIFIER fn_enter TOK_LPAREN params TOK_RPAREN nls block nls
        { --function_depth; loop_depth = $<num>3; check_not_builtin($2, @2.first_line);
          $$ = new_node(D_FUNC, @1.first_line); $$->name = $2; $$->list = $5; $$->b = $8; }
    ;

params
    : %empty                            { $$ = new_list(); }
    | param_list                        { $$ = $1; }
    | param_list TOK_COMMA              { $$ = $1; }
    ;

param_list
    : param                             { $$ = list_add(new_list(), $1); }
    | param_list TOK_COMMA param        { $$ = list_add($1, $3); }
    ;

/* "$name" is a reference parameter: it aliases the caller's variable. */
param
    : ref_opt TOK_IDENTIFIER
        { check_not_builtin($2, @2.first_line);
          $$ = new_node(D_PARAM, @2.first_line); $$->name = $2; $$->op = $1; }
    ;

ref_opt
    : %empty   { $$ = 0; }
    | TOK_REF  { $$ = 1; }
    ;

/* ---------------- Clubs (classes) ---------------- */

club_enter : %empty { ++club_depth; current_access = ACC_PRIVATE; } ;

club_decl
    : TOK_CLUB TOK_IDENTIFIER club_enter parents_opt nls TOK_LBRACE nls members TOK_RBRACE nls
        { --club_depth; check_not_builtin($2, @2.first_line);
          $$ = new_node(D_CLUB, @1.first_line); $$->name = $2;
          $$->list2 = $4; $$->list = $8; }
    ;

parents_opt
    : %empty                            { $$ = new_list(); }
    | TOK_COLON parent_list             { $$ = $2; }
    ;

parent_list
    : parent                            { $$ = list_add(new_list(), $1); }
    | parent_list TOK_COMMA parent      { $$ = list_add($1, $3); }
    ;

/* [meta] [public|protected|private] ParentName ; omitted access = private */
parent
    : meta_opt access_opt TOK_IDENTIFIER
        { $$ = new_node(D_PARENT, @3.first_line); $$->name = $3;
          $$->is_meta = $1; $$->access = $2; }
    ;

access
    : TOK_PUBLIC     { $$ = ACC_PUBLIC; }
    | TOK_PROTECTED  { $$ = ACC_PROTECTED; }
    | TOK_PRIVATE    { $$ = ACC_PRIVATE; }
    ;

access_opt
    : %empty   { $$ = ACC_PRIVATE; }
    | access   { $$ = $1; }
    ;

meta_opt
    : %empty   { $$ = 0; }
    | TOK_META { $$ = 1; }
    ;

remix_opt
    : %empty    { $$ = 0; }
    | TOK_REMIX { $$ = 1; }
    ;

members
    : %empty                            { $$ = new_list(); }
    | members member                    { $$ = $2 ? list_add($1, $2) : $1; }
    ;

member
    /* public: / private: / protected: changes the access of what follows */
    : access TOK_COLON nls              { current_access = $1; $$ = NULL; }
    /* field: let name [be default] */
    | TOK_LET TOK_IDENTIFIER TOK_NEWLINE nls
        { $$ = new_node(M_FIELD, @1.first_line); $$->name = $2; $$->access = current_access; }
    | TOK_LET TOK_IDENTIFIER TOK_ASSIGN expr TOK_NEWLINE nls
        { $$ = new_node(M_FIELD, @1.first_line); $$->name = $2; $$->a = $4;
          $$->access = current_access; }
    /* method: [meta] cook name(params) [remix] { ... } */
    | meta_opt TOK_COOK TOK_IDENTIFIER fn_enter TOK_LPAREN params TOK_RPAREN remix_opt nls block nls
        { --function_depth; loop_depth = $<num>4;
          $$ = new_node(M_METHOD, @2.first_line); $$->name = $3; $$->list = $6; $$->b = $10;
          $$->is_meta = $1; $$->is_remix = $8; $$->access = current_access; }
    /* constructor: ClubName(params) [: init, init] { ... } */
    | TOK_IDENTIFIER fn_enter TOK_LPAREN params TOK_RPAREN init_opt nls block nls
        { --function_depth; loop_depth = $<num>2;
          $$ = new_node(M_CTOR, @1.first_line); $$->name = $1; $$->list = $4;
          $$->list2 = $6; $$->b = $8; $$->access = current_access; }
    /* destructor: [meta] ~ClubName() { ... } */
    | meta_opt TOK_NOT TOK_IDENTIFIER fn_enter TOK_LPAREN TOK_RPAREN nls block nls
        { --function_depth; loop_depth = $<num>4;
          $$ = new_node(M_DTOR, @2.first_line); $$->name = $3; $$->b = $8;
          $$->is_meta = $1; $$->access = current_access; }
    ;

init_opt
    : %empty                            { $$ = new_list(); }
    | TOK_COLON init_list               { $$ = $2; }
    ;

init_list
    : init_item                         { $$ = list_add(new_list(), $1); }
    | init_list TOK_COMMA init_item     { $$ = list_add($1, $3); }
    ;

/* score(initial) for a field, Player(initial) for a parent club */
init_item
    : TOK_IDENTIFIER TOK_LPAREN args TOK_RPAREN
        { $$ = new_node(D_INIT, @1.first_line); $$->name = $1; $$->list = $3; }
    ;

/* ---------------- Expressions ---------------- */

expr
    : expr TOK_OR expr                  { $$ = new_node(N_OR, @2.first_line); $$->a = $1; $$->b = $3; }
    | expr TOK_AND expr                 { $$ = new_node(N_AND, @2.first_line); $$->a = $1; $$->b = $3; }
    | expr TOK_EQ expr                  { $$ = binary(TOK_EQ, $1, $3, @2.first_line); }
    | expr TOK_NE expr                  { $$ = binary(TOK_NE, $1, $3, @2.first_line); }
    | expr TOK_LT expr                  { $$ = binary(TOK_LT, $1, $3, @2.first_line); }
    | expr TOK_LE expr                  { $$ = binary(TOK_LE, $1, $3, @2.first_line); }
    | expr TOK_GT expr                  { $$ = binary(TOK_GT, $1, $3, @2.first_line); }
    | expr TOK_GE expr                  { $$ = binary(TOK_GE, $1, $3, @2.first_line); }
    | expr TOK_PLUS expr                { $$ = binary(TOK_PLUS, $1, $3, @2.first_line); }
    | expr TOK_MINUS expr               { $$ = binary(TOK_MINUS, $1, $3, @2.first_line); }
    | expr TOK_STAR expr                { $$ = binary(TOK_STAR, $1, $3, @2.first_line); }
    | expr TOK_SLASH expr               { $$ = binary(TOK_SLASH, $1, $3, @2.first_line); }
    | expr TOK_PERCENT expr             { $$ = binary(TOK_PERCENT, $1, $3, @2.first_line); }
    | TOK_NOT expr                      { $$ = new_node(N_NOT, @1.first_line); $$->a = $2; }
    | TOK_NEGATE expr                   { $$ = new_node(N_NEG, @1.first_line); $$->a = $2; }
    | TOK_MINUS expr %prec UNARY        { $$ = new_node(N_NEG, @1.first_line); $$->a = $2; }
    | postfix                           { $$ = $1; }
    ;

/* Calls, indexing and member access bind tighter than any operator. */
postfix
    : primary                           { $$ = $1; }
    | postfix TOK_LPAREN args TOK_RPAREN
        { $$ = new_node(N_CALL, @2.first_line); $$->a = $1; $$->list = $3; }
    | postfix TOK_LBRACKET expr TOK_RBRACKET
        { $$ = new_node(N_INDEX, @2.first_line); $$->a = $1; $$->b = $3; }
    | postfix TOK_DOT TOK_IDENTIFIER
        { $$ = new_node(N_MEMBER, @2.first_line); $$->a = $1; $$->name = $3; }
    | postfix TOK_DOT TOK_IDENTIFIER TOK_SCOPE TOK_IDENTIFIER
        { $$ = new_node(N_QUALIFIED, @2.first_line); $$->a = $1; $$->name2 = $3; $$->name = $5; }
    | TOK_SELF TOK_ARROW TOK_IDENTIFIER
        { if (!club_depth) semantic_error(@1.first_line, "'ts' can only be used inside a club");
          $$ = new_node(N_ARROW, @1.first_line); $$->name = $3; }
    | TOK_SELF TOK_ARROW TOK_IDENTIFIER TOK_SCOPE TOK_IDENTIFIER
        { if (!club_depth) semantic_error(@1.first_line, "'ts' can only be used inside a club");
          $$ = new_node(N_ARROW_QUALIFIED, @1.first_line); $$->name2 = $3; $$->name = $5; }
    ;

primary
    : TOK_INT_LITERAL                   { $$ = new_node(N_INT, @1.first_line); $$->ival = $1; }
    | TOK_FLOAT_LITERAL                 { $$ = new_node(N_FLOAT, @1.first_line); $$->fval = $1; }
    | TOK_TEXT_LITERAL                  { $$ = new_node(N_TEXT, @1.first_line); $$->name = $1; }
    | TOK_TRUE
        { if (function_depth) semantic_error(@1.first_line, "use 'green_flag' inside a function, not 'nocap'");
          $$ = new_node(N_BOOL, @1.first_line); $$->ival = 1; }
    | TOK_FALSE
        { if (function_depth) semantic_error(@1.first_line, "use 'red_flag' inside a function, not 'cap'");
          $$ = new_node(N_BOOL, @1.first_line); $$->ival = 0; }
    | TOK_GREEN_FLAG
        { if (!function_depth) semantic_error(@1.first_line, "'green_flag' can only be used inside a function; use 'nocap'");
          $$ = new_node(N_BOOL, @1.first_line); $$->ival = 1; }
    | TOK_RED_FLAG
        { if (!function_depth) semantic_error(@1.first_line, "'red_flag' can only be used inside a function; use 'cap'");
          $$ = new_node(N_BOOL, @1.first_line); $$->ival = 0; }
    | TOK_NULL                          { $$ = new_node(N_GHOST, @1.first_line); }
    | TOK_IDENTIFIER                    { $$ = new_node(N_NAME, @1.first_line); $$->name = $1; }
    | TOK_LPAREN expr TOK_RPAREN        { $$ = $2; }
    | TOK_LBRACKET args TOK_RBRACKET    { $$ = new_node(N_LIST, @1.first_line); $$->list = $2; }
    ;

/* Argument lists and list literals: empty, or items with one optional
 * trailing comma (Decision 63). */
args
    : %empty                            { $$ = new_list(); }
    | arg_list                          { $$ = $1; }
    | arg_list TOK_COMMA                { $$ = $1; }
    ;

arg_list
    : expr                              { $$ = list_add(new_list(), $1); }
    | arg_list TOK_COMMA expr           { $$ = list_add($1, $3); }
    ;

%%

/* ================================================================== */
/* RUNTIME VALUES                                                      */
/* ================================================================== */
typedef enum { V_GHOST, V_BOOL, V_INT, V_FLOAT, V_TEXT, V_LIST, V_MEMBER, V_NOVALUE } VType;

typedef struct Value Value;
typedef struct Club Club;

typedef struct { int count; Value **items; } List;
typedef struct { Club *club; int count; Value **fields; } Member;

struct Value {
    VType type;
    union {
        int b;
        long long i;
        double f;
        char *s;
        List *list;
        Member *member;
    } as;
};

/* One field slot in a club's layout (parent fields come first). */
typedef struct { char *name; Club *owner; int access; Node *init; } FieldInfo;

struct Club {
    char *name;
    Node *decl;
    Club *parent;
    int parent_access;
    int field_count;
    FieldInfo *fields;
    Club *next;
};

/* Variables live in scopes. A scope is a linked list of variables. */
typedef struct Var {
    char *name;
    Value *slot;        /* where the value is stored */
    int owned;          /* 0 for $ reference parameters (alias) */
    struct Var *next;
} Var;

typedef struct Scope { Var *vars; struct Scope *parent; } Scope;

/* Execution context: current scope, the club whose code is running and
 * the receiver "ts" (both NULL outside methods). */
typedef struct { Scope *scope; Club *club; Value *self; } Ctx;

typedef enum { F_NORMAL, F_BREAK, F_CONTINUE, F_RETURN } Flow;

static Scope global_scope;
static Node **functions;
static int function_count;
static Club *clubs;
static Value *return_value;
static int call_depth;

static Value *eval(Node *n, Ctx *cx);
static Value *eval_any(Node *n, Ctx *cx);
static Value *eval_ref(Node *n, Ctx *cx);
static Flow exec(Node *n, Ctx *cx);
static Flow exec_block(Node *block, Ctx *cx);
static void destroy_value(Value *v);

/* ---------------- Errors and output ---------------- */

_Noreturn void report_error(const char *kind, int line, const char *message)
{
    if (output_file) {
        if (!output_at_line_start) { fputc('\n', output_file); fputc('\n', stdout); }
        fprintf(output_file, "%s - LINE %d - %s\n", kind, line, message);
        fclose(output_file);
    }
    fflush(stdout);
    fprintf(stderr, "%s - LINE %d - %s\n", kind, line, message);
    exit(1);
}

void yyerror(const char *message)
{
    char full[600];
    snprintf(full, sizeof full, "%s%s", message,
             strstr(message, "unexpected -,") ? " (binary '-' is not Z++; subtract with 'lose')" : "");
    report_error("SYNTAX ERROR", yylloc.first_line, full);
}

_Noreturn static void runtime_error(int line, const char *fmt, ...)
{
    char message[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(message, sizeof message, fmt, ap);
    va_end(ap);
    report_error("RUNTIME ERROR", line, message);
}

/* Program output goes to the output file and is echoed on the console. */
static void emit(const char *text)
{
    if (!*text) return;
    fputs(text, output_file);
    fputs(text, stdout);
    output_at_line_start = text[strlen(text) - 1] == '\n';
}

/* ---------------- Value helpers ---------------- */

static Value *new_value(VType type)
{
    Value *v = xmalloc(sizeof *v);
    v->type = type;
    return v;
}

static Value *make_int(long long i)   { Value *v = new_value(V_INT); v->as.i = i; return v; }
static Value *make_float(double f)    { Value *v = new_value(V_FLOAT); v->as.f = f; return v; }
static Value *make_bool(int b)        { Value *v = new_value(V_BOOL); v->as.b = b != 0; return v; }
static Value *make_text(const char *s){ Value *v = new_value(V_TEXT); v->as.s = copy_text(s); return v; }

static Value *make_list(int count)
{
    Value *v = new_value(V_LIST);
    v->as.list = xmalloc(sizeof(List));
    v->as.list->count = count;
    v->as.list->items = xmalloc((size_t)(count ? count : 1) * sizeof(Value *));
    return v;
}

static const char *type_name(Value *v)
{
    switch (v->type) {
    case V_GHOST: return "ghost";
    case V_BOOL: return "bool";
    case V_INT: return "int";
    case V_FLOAT: return "float";
    case V_TEXT: return "text";
    case V_LIST: return "list";
    case V_MEMBER: return v->as.member->club->name;
    default: return "no value";
    }
}

/* Deep copy: Z++ values are copied on assignment, argument passing and
 * return, so two variables never share one list or member. */
static Value *copy_value(Value *v)
{
    Value *c = new_value(v->type);
    *c = *v;
    if (v->type == V_TEXT) {
        c->as.s = copy_text(v->as.s);
    } else if (v->type == V_LIST) {
        c = make_list(v->as.list->count);
        for (int i = 0; i < v->as.list->count; ++i)
            c->as.list->items[i] = copy_value(v->as.list->items[i]);
    } else if (v->type == V_MEMBER) {
        Member *m = xmalloc(sizeof *m);
        m->club = v->as.member->club;
        m->count = v->as.member->count;
        m->fields = xmalloc((size_t)(m->count ? m->count : 1) * sizeof(Value *));
        for (int i = 0; i < m->count; ++i)
            m->fields[i] = copy_value(v->as.member->fields[i]);
        c->as.member = m;
    }
    return c;
}

static int is_number(Value *v) { return v->type == V_INT || v->type == V_FLOAT; }
static double as_double(Value *v) { return v->type == V_INT ? (double)v->as.i : v->as.f; }

/* Text form of a value, as tea() prints it. */
static void append(char **buf, size_t *len, size_t *cap, const char *s)
{
    size_t n = strlen(s);
    while (*len + n + 1 > *cap) {
        *cap = *cap ? *cap * 2 : 64;
        *buf = realloc(*buf, *cap);
        if (!*buf) { fputs("out of memory\n", stderr); exit(3); }
    }
    memcpy(*buf + *len, s, n + 1);
    *len += n;
}

static void show_into(Value *v, char **buf, size_t *len, size_t *cap, int quote_text)
{
    char tmp[64];
    switch (v->type) {
    case V_GHOST: append(buf, len, cap, "ghost"); break;
    case V_BOOL: append(buf, len, cap, v->as.b ? "nocap" : "cap"); break;
    case V_INT: snprintf(tmp, sizeof tmp, "%lld", v->as.i); append(buf, len, cap, tmp); break;
    case V_FLOAT:
        snprintf(tmp, sizeof tmp, "%.10g", v->as.f);
        if (!strpbrk(tmp, ".eni")) strcat(tmp, ".0");   /* 150 -> 150.0 */
        append(buf, len, cap, tmp);
        break;
    case V_TEXT:
        if (quote_text) append(buf, len, cap, "\"");
        append(buf, len, cap, v->as.s);
        if (quote_text) append(buf, len, cap, "\"");
        break;
    case V_LIST:
        append(buf, len, cap, "[");
        for (int i = 0; i < v->as.list->count; ++i) {
            if (i) append(buf, len, cap, ", ");
            show_into(v->as.list->items[i], buf, len, cap, 1);
        }
        append(buf, len, cap, "]");
        break;
    case V_MEMBER: {
        Member *m = v->as.member;
        append(buf, len, cap, m->club->name);
        append(buf, len, cap, "{");
        for (int i = 0; i < m->count; ++i) {
            if (i) append(buf, len, cap, ", ");
            append(buf, len, cap, m->club->fields[i].name);
            append(buf, len, cap, ": ");
            show_into(m->fields[i], buf, len, cap, 1);
        }
        append(buf, len, cap, "}");
        break;
    }
    default: append(buf, len, cap, "<no value>");
    }
}

static char *show(Value *v)
{
    char *buf = NULL;
    size_t len = 0, cap = 0;
    append(&buf, &len, &cap, "");
    show_into(v, &buf, &len, &cap, 0);
    return buf;
}

static int values_equal(Value *a, Value *b)
{
    if (is_number(a) && is_number(b)) {
        if (a->type == V_INT && b->type == V_INT) return a->as.i == b->as.i;
        return as_double(a) == as_double(b);
    }
    if (a->type != b->type) return 0;
    switch (a->type) {
    case V_GHOST: return 1;
    case V_BOOL: return a->as.b == b->as.b;
    case V_TEXT: return strcmp(a->as.s, b->as.s) == 0;
    case V_LIST:
        if (a->as.list->count != b->as.list->count) return 0;
        for (int i = 0; i < a->as.list->count; ++i)
            if (!values_equal(a->as.list->items[i], b->as.list->items[i])) return 0;
        return 1;
    case V_MEMBER:
        if (a->as.member->club != b->as.member->club) return 0;
        for (int i = 0; i < a->as.member->count; ++i)
            if (!values_equal(a->as.member->fields[i], b->as.member->fields[i])) return 0;
        return 1;
    default: return 0;
    }
}

/* ---------------- Scopes ---------------- */

static Var *find_var(Scope *scope, const char *name)
{
    for (; scope; scope = scope->parent)
        for (Var *v = scope->vars; v; v = v->next)
            if (strcmp(v->name, name) == 0) return v;
    return NULL;
}

static void declare(Scope *scope, const char *name, Value *slot, int owned, int line)
{
    for (Var *v = scope->vars; v; v = v->next)
        if (strcmp(v->name, name) == 0)
            runtime_error(line, "'%s' is already declared in this scope", name);
    Var *var = xmalloc(sizeof *var);
    var->name = copy_text(name);
    var->slot = slot;
    var->owned = owned;
    var->next = scope->vars;            /* newest first */
    scope->vars = var;
}

/* Leaving a scope destroys its members, newest first (Decision 106). */
static void leave_scope(Scope *scope)
{
    for (Var *v = scope->vars; v; v = v->next)
        if (v->owned) destroy_value(v->slot);
}

static Node *find_function(const char *name)
{
    for (int i = 0; i < function_count; ++i)
        if (strcmp(functions[i]->name, name) == 0) return functions[i];
    return NULL;
}

static Club *find_club(const char *name)
{
    for (Club *c = clubs; c; c = c->next)
        if (strcmp(c->name, name) == 0) return c;
    return NULL;
}

static int is_same_or_child(Club *child, Club *ancestor)
{
    for (; child; child = child->parent)
        if (child == ancestor) return 1;
    return 0;
}

/* ================================================================== */
/* CLUBS: layout, access checks, construction, destruction             */
/* ================================================================== */

static const char *access_name(int access)
{
    return access == ACC_PUBLIC ? "public" : access == ACC_PROTECTED ? "protected" : "private";
}

/* Can code running in cx->club use a member declared in "owner" with the
 * given access, reached through a receiver whose club is "receiver"? */
static void check_access(Club *owner, int access, Club *receiver, Ctx *cx,
                         const char *what, int line)
{
    if (cx->club == owner) return;              /* own code sees everything */
    int effective = access;                     /* inheritance can only restrict */
    for (Club *k = receiver; k && k != owner; k = k->parent)
        if (k->parent_access > effective) effective = k->parent_access;
    if (effective == ACC_PUBLIC) return;
    if (access != ACC_PRIVATE && cx->club &&
        is_same_or_child(receiver, cx->club) && is_same_or_child(cx->club, owner))
        return;                                 /* protected: allowed in children */
    runtime_error(line, "'%s' is %s in club %s", what,
                  access == ACC_PRIVATE ? "private" : "not accessible", owner->name);
}

/* Field lookup starts at "start" and goes up to the parents. A child field
 * with the same name hides the parent's field. */
static int find_field(Club *layout, Club *start, const char *name)
{
    for (Club *k = start; k; k = k->parent)
        for (int i = 0; i < layout->field_count; ++i)
            if (layout->fields[i].owner == k && strcmp(layout->fields[i].name, name) == 0)
                return i;
    return -1;
}

static Value *field_slot(Value *receiver, Club *start, const char *name, Ctx *cx, int line)
{
    if (receiver->type != V_MEMBER)
        runtime_error(line, "cannot read field '%s' of a %s value", name, type_name(receiver));
    Member *m = receiver->as.member;
    int index = find_field(m->club, start, name);
    if (index < 0) runtime_error(line, "club %s has no field '%s'", m->club->name, name);
    FieldInfo *f = &m->club->fields[index];
    check_access(f->owner, f->access, m->club, cx, name, line);
    return m->fields[index];
}

/* Find a method in club "start" or its parents by name, then by number of
 * arguments (overloads are chosen by argument count). */
static Node *lookup_method(Club *start, const char *name, int argc, Club **owner, int *name_found)
{
    for (Club *k = start; k; k = k->parent) {
        int seen = 0;
        NodeList *members = k->decl->list;
        for (int i = 0; i < members->count; ++i) {
            Node *m = members->items[i];
            if (m->kind != M_METHOD || strcmp(m->name, name) != 0) continue;
            seen = 1;
            if (m->list->count == argc) { *owner = k; return m; }
        }
        if (seen) { *name_found = 1; return NULL; }   /* child name hides parent */
    }
    return NULL;
}

static Node *find_ctor(Club *c, int argc, int *has_ctor)
{
    *has_ctor = 0;
    NodeList *members = c->decl->list;
    for (int i = 0; i < members->count; ++i) {
        Node *m = members->items[i];
        if (m->kind != M_CTOR) continue;
        *has_ctor = 1;
        if (m->list->count == argc) return m;
    }
    return NULL;
}

/* Record every club before the program runs (clubs are declarations). */
static void register_club(Node *decl)
{
    if (find_club(decl->name) || find_function(decl->name))
        runtime_error(decl->line, "'%s' is already declared", decl->name);
    Club *c = xmalloc(sizeof *c);
    c->name = decl->name;
    c->decl = decl;
    if (decl->list2->count > 1)
        runtime_error(decl->line, "club %s: this interpreter supports one parent club only", decl->name);
    if (decl->list2->count == 1) {
        Node *p = decl->list2->items[0];
        c->parent = find_club(p->name);
        if (!c->parent) runtime_error(p->line, "unknown parent club '%s' (declare it first)", p->name);
        c->parent_access = p->access;
    }
    /* Field layout: parent fields first, then our own. */
    int parent_fields = c->parent ? c->parent->field_count : 0, own = 0;
    for (int i = 0; i < decl->list->count; ++i)
        if (decl->list->items[i]->kind == M_FIELD) ++own;
    c->field_count = parent_fields + own;
    c->fields = xmalloc((size_t)(c->field_count ? c->field_count : 1) * sizeof(FieldInfo));
    for (int i = 0; i < parent_fields; ++i) c->fields[i] = c->parent->fields[i];
    int k = parent_fields;
    for (int i = 0; i < decl->list->count; ++i) {
        Node *m = decl->list->items[i];
        m->club = c;
        if (m->kind == M_FIELD) {
            for (int j = parent_fields; j < k; ++j)
                if (strcmp(c->fields[j].name, m->name) == 0)
                    runtime_error(m->line, "field '%s' is declared twice", m->name);
            c->fields[k].name = m->name;
            c->fields[k].owner = c;
            c->fields[k].access = m->access;
            c->fields[k].init = m->a;
            ++k;
        } else if ((m->kind == M_CTOR || m->kind == M_DTOR) && strcmp(m->name, c->name) != 0) {
            runtime_error(m->line, "constructor/destructor name '%s' must match club %s", m->name, c->name);
        } else if (m->kind == M_METHOD) {
            /* meta methods and their overrides can be overridden again. */
            Club *owner = NULL;
            int found = 0;
            Node *inherited = c->parent ? lookup_method(c->parent, m->name, m->list->count, &owner, &found) : NULL;
            m->overridable = m->is_meta || (inherited && inherited->overridable);
            if (m->is_remix && !(inherited && inherited->overridable))
                runtime_error(m->line, "'%s' is marked remix but no parent has a meta method to override", m->name);
        }
    }
    c->next = clubs;
    clubs = c;
}

static void bind_params(Scope *scope, NodeList *params, NodeList *args, Ctx *caller, int line);


/* Build one club part of member "mv": parent part first, then own fields
 * in declaration order, then the constructor body (Decision 86). */
static void construct_part(Value *mv, Club *c, NodeList *args, Ctx *argctx, int line)
{
    int has_ctor;
    Node *ctor = find_ctor(c, args->count, &has_ctor);
    if (!ctor && (has_ctor || args->count != 0))
        runtime_error(line, "club %s has no constructor taking %d argument(s)", c->name, args->count);
    if (ctor && ctor->access != ACC_PUBLIC && argctx->club != c) {
        /* a child club may call a protected parent constructor */
        int ok = ctor->access == ACC_PROTECTED && argctx->club && is_same_or_child(argctx->club, c);
        if (!ok) runtime_error(line, "constructor of %s is %s", c->name, access_name(ctor->access));
    }

    Scope *params = xmalloc(sizeof *params);
    params->parent = &global_scope;
    if (ctor) bind_params(params, ctor->list, args, argctx, line);
    Ctx inner = { params, c, mv };
    NodeList *inits = ctor ? ctor->list2 : NULL;

    /* Check the initializer list names a parent or an own field. */
    for (int i = 0; inits && i < inits->count; ++i) {
        Node *it = inits->items[i];
        int ok = (c->parent && strcmp(it->name, c->parent->name) == 0);
        for (int j = 0; !ok && j < c->field_count; ++j)
            ok = c->fields[j].owner == c && strcmp(c->fields[j].name, it->name) == 0;
        if (!ok) runtime_error(it->line, "'%s' is not a parent or field of club %s", it->name, c->name);
    }

    if (c->parent) {
        NodeList *parent_args = new_list();
        Ctx *parent_ctx = &inner;
        for (int i = 0; inits && i < inits->count; ++i)
            if (strcmp(inits->items[i]->name, c->parent->name) == 0)
                parent_args = inits->items[i]->list;
        construct_part(mv, c->parent, parent_args, parent_ctx, line);
    }

    for (int j = 0; j < c->field_count; ++j) {
        FieldInfo *f = &c->fields[j];
        if (f->owner != c) continue;
        Node *init_entry = NULL;
        for (int i = 0; inits && i < inits->count; ++i)
            if (strcmp(inits->items[i]->name, f->name) == 0) init_entry = inits->items[i];
        Value *v;
        if (init_entry) {
            if (init_entry->list->count != 1)
                runtime_error(init_entry->line, "field initializer '%s' needs exactly one value", f->name);
            v = eval(init_entry->list->items[0], &inner);
        } else if (f->init) {
            Ctx field_ctx = { &global_scope, c, mv };
            v = eval(f->init, &field_ctx);
        } else {
            v = new_value(V_GHOST);
        }
        *mv->as.member->fields[j] = *v;
    }

    if (ctor && exec_block(ctor->b, &inner) == F_RETURN)
        runtime_error(ctor->line, "'ngl' is not allowed in a constructor");
    leave_scope(params);
}

static Value *construct(Club *c, NodeList *args, Ctx *caller, int line)
{
    Value *mv = new_value(V_MEMBER);
    Member *m = xmalloc(sizeof *m);
    m->club = c;
    m->count = c->field_count;
    m->fields = xmalloc((size_t)(m->count ? m->count : 1) * sizeof(Value *));
    for (int i = 0; i < m->count; ++i) m->fields[i] = new_value(V_GHOST);
    mv->as.member = m;
    construct_part(mv, c, args, caller, line);
    return mv;
}

/* Destructor body, then own fields in reverse order, then the parent part
 * (Decision 108). */
static void destroy_part(Value *mv, Club *c)
{
    NodeList *members = c->decl->list;
    for (int i = 0; i < members->count; ++i) {
        Node *d = members->items[i];
        if (d->kind != M_DTOR) continue;
        Scope *scope = xmalloc(sizeof *scope);
        scope->parent = &global_scope;
        Ctx inner = { scope, c, mv };
        Value *pending = return_value;  /* a destructor may run while a ngl value waits */
        if (exec_block(d->b, &inner) == F_RETURN)
            runtime_error(d->line, "'ngl' is not allowed in a destructor");
        return_value = pending;
    }
    for (int j = c->field_count - 1; j >= 0; --j)
        if (c->fields[j].owner == c) destroy_value(mv->as.member->fields[j]);
    if (c->parent) destroy_part(mv, c->parent);
}

static void destroy_value(Value *v)
{
    if (v->type == V_MEMBER) {
        destroy_part(v, v->as.member->club);
    } else if (v->type == V_LIST) {
        for (int i = v->as.list->count - 1; i >= 0; --i) destroy_value(v->as.list->items[i]);
    }
}

/* ================================================================== */
/* CALLS                                                               */
/* ================================================================== */

/* Normal parameters get a copy of the argument. "$" parameters share the
 * caller's storage, so writes inside the function change the caller. */
static void bind_params(Scope *scope, NodeList *params, NodeList *args, Ctx *caller, int line)
{
    for (int i = 0; i < params->count; ++i) {
        Node *p = params->items[i];
        Node *arg = args->items[i];
        if (p->op) {
            if (!is_storage(arg))
                runtime_error(line, "argument for $%s must be a variable, field or list element", p->name);
            declare(scope, p->name, eval_ref(arg, caller), 0, line);
        } else {
            declare(scope, p->name, eval(arg, caller), 1, line);
        }
    }
}

static Value *finish_call(Node *body, Scope *scope, Club *club, Value *self)
{
    if (++call_depth > 2000) runtime_error(body->line, "too many nested calls (infinite recursion?)");
    Ctx inner = { scope, club, self };
    Flow flow = exec_block(body, &inner);
    Value *result = (flow == F_RETURN) ? return_value : new_value(V_NOVALUE);
    return_value = NULL;
    leave_scope(scope);                 /* parameters are destroyed after the result is ready */
    --call_depth;
    return result;
}

static Value *call_function(Node *fn, NodeList *args, Ctx *caller, int line)
{
    if (fn->list->count != args->count)
        runtime_error(line, "%s() expects %d argument(s) but got %d", fn->name, fn->list->count, args->count);
    Scope *scope = xmalloc(sizeof *scope);
    scope->parent = &global_scope;
    bind_params(scope, fn->list, args, caller, line);
    return finish_call(fn->b, scope, NULL, NULL);
}

/* receiver.method(args): start looking in "start"; if the method found is
 * meta (overridable) and the call is not qualified, use the most derived
 * override for the receiver's real club (dynamic dispatch). */
static Value *call_method(Value *receiver, Club *start, const char *name, NodeList *args,
                          int dynamic, Ctx *caller, int line)
{
    if (receiver->type != V_MEMBER)
        runtime_error(line, "cannot call method '%s' on a %s value", name, type_name(receiver));
    Club *real = receiver->as.member->club;
    if (!is_same_or_child(real, start))
        runtime_error(line, "%s is not a parent of %s", start->name, real->name);
    Club *owner = NULL;
    int name_found = 0;
    Node *m = lookup_method(start, name, args->count, &owner, &name_found);
    if (!m) {
        if (name_found) runtime_error(line, "method '%s' does not take %d argument(s)", name, args->count);
        runtime_error(line, "club %s has no method '%s'", start->name, name);
    }
    check_access(owner, m->access, real, caller, name, line);
    if (dynamic && m->overridable && real != start) {
        Club *o2 = NULL;
        int f2 = 0;
        Node *m2 = lookup_method(real, name, args->count, &o2, &f2);
        if (m2 && m2->overridable) { m = m2; owner = o2; }
    }
    Scope *scope = xmalloc(sizeof *scope);
    scope->parent = &global_scope;
    bind_params(scope, m->list, args, caller, line);
    return finish_call(m->b, scope, owner, receiver);
}

/* ================================================================== */
/* BUILT-IN LIBRARY                                                    */
/* ================================================================== */

static unsigned long long random_state = 2207003ULL;   /* fixed seed: same output every run */

static unsigned long long next_random(void)
{
    random_state = random_state * 6364136223846793005ULL + 1442695040888963407ULL;
    return random_state >> 33;
}

static void need_args(const char *name, int argc, int lo, int hi, int line)
{
    if (argc < lo || argc > hi) {
        if (lo == hi) runtime_error(line, "%s() expects %d argument(s) but got %d", name, lo, argc);
        runtime_error(line, "%s() expects %d to %d arguments but got %d", name, lo, hi, argc);
    }
}

static void need_type(Value *v, VType type, const char *name, int line)
{
    if (v->type != type) {
        Value probe = { type, { 0 } };
        runtime_error(line, "%s() expects a %s argument, got %s", name, type_name(&probe), type_name(v));
    }
}

static void need_number(Value *v, const char *name, int line)
{
    if (!is_number(v)) runtime_error(line, "%s() expects a number, got %s", name, type_name(v));
}

static int compare_for_sort(Value *a, Value *b)
{
    if (is_number(a)) {
        double x = as_double(a), y = as_double(b);
        return (x > y) - (x < y);
    }
    return strcmp(a->as.s, b->as.s);
}

/* rank / rank_down: stable insertion sort on a new list. */
static Value *sorted_copy(Value *list, int descending, const char *name, int line)
{
    Value *out = copy_value(list);
    List *l = out->as.list;
    int numbers = 0, texts = 0;
    for (int i = 0; i < l->count; ++i) {
        if (is_number(l->items[i])) ++numbers;
        else if (l->items[i]->type == V_TEXT) ++texts;
        else runtime_error(line, "%s() can only sort numbers or text, found %s", name, type_name(l->items[i]));
    }
    if (numbers && texts) runtime_error(line, "%s() cannot sort a mix of numbers and text", name);
    for (int i = 1; i < l->count; ++i) {
        Value *key = l->items[i];
        int j = i - 1;
        while (j >= 0) {
            int c = compare_for_sort(l->items[j], key);
            if (descending ? c >= 0 : c <= 0) break;
            l->items[j + 1] = l->items[j];
            --j;
        }
        l->items[j + 1] = key;
    }
    return out;
}

static Value *call_builtin(const char *name, Value **v, int argc, int line)
{
    if (strcmp(name, "tea") == 0) {                    /* print, no newline */
        for (int i = 0; i < argc; ++i) emit(show(v[i]));
        fflush(stdout);
        return new_value(V_NOVALUE);
    }
    if (strcmp(name, "spill") == 0) {                  /* read a non-blank line */
        need_args(name, argc, 0, 1, line);
        if (argc == 1) { need_type(v[0], V_TEXT, name, line); fputs(v[0]->as.s, stdout); fflush(stdout); }
        char buf[1024];
        while (fgets(buf, sizeof buf, stdin)) {
            buf[strcspn(buf, "\r\n")] = '\0';
            for (char *p = buf; *p; ++p)
                if (*p != ' ' && *p != '\t') return make_text(buf);
        }
        runtime_error(line, "spill() reached end of input");
    }
    if (strcmp(name, "range") == 0) {
        need_args(name, argc, 1, 3, line);
        for (int i = 0; i < argc; ++i) need_type(v[i], V_INT, name, line);
        long long start = argc > 1 ? v[0]->as.i : 0;
        long long stop = argc > 1 ? v[1]->as.i : v[0]->as.i;
        long long step = argc > 2 ? v[2]->as.i : 1;
        if (step == 0) runtime_error(line, "range() step cannot be zero");
        long long n = 0;
        if (step > 0 && start < stop) n = (stop - start + step - 1) / step;
        if (step < 0 && start > stop) n = (start - stop - step - 1) / -step;
        if (n > 1000000) runtime_error(line, "range() is too large");
        Value *out = make_list((int)n);
        for (long long i = 0; i < n; ++i) out->as.list->items[i] = make_int(start + i * step);
        return out;
    }
    if (strcmp(name, "int") == 0) {
        need_args(name, argc, 1, 1, line);
        if (v[0]->type == V_INT) return make_int(v[0]->as.i);
        if (v[0]->type == V_FLOAT) return make_int((long long)v[0]->as.f);
        if (v[0]->type == V_TEXT) {
            char *end;
            long long value = strtoll(v[0]->as.s, &end, 10);
            while (*end == ' ' || *end == '\t') ++end;
            if (end == v[0]->as.s || *end) runtime_error(line, "int() cannot convert \"%s\"", v[0]->as.s);
            return make_int(value);
        }
        runtime_error(line, "int() cannot convert a %s", type_name(v[0]));
    }
    if (strcmp(name, "aura") == 0) {                   /* length */
        need_args(name, argc, 1, 1, line);
        if (v[0]->type == V_TEXT) return make_int((long long)strlen(v[0]->as.s));
        if (v[0]->type == V_LIST) return make_int(v[0]->as.list->count);
        runtime_error(line, "aura() expects text or a list, got %s", type_name(v[0]));
    }
    if (strcmp(name, "good_vibes") == 0) {             /* absolute value */
        need_args(name, argc, 1, 1, line);
        need_number(v[0], name, line);
        return v[0]->type == V_INT ? make_int(llabs(v[0]->as.i)) : make_float(fabs(v[0]->as.f));
    }
    if (strcmp(name, "pow") == 0) {
        need_args(name, argc, 2, 2, line);
        need_number(v[0], name, line);
        need_number(v[1], name, line);
        if (v[0]->type == V_INT && v[1]->type == V_INT && v[1]->as.i >= 0) {
            long long result = 1;
            for (long long i = 0; i < v[1]->as.i; ++i)
                if (__builtin_mul_overflow(result, v[0]->as.i, &result))
                    runtime_error(line, "pow() result is too large");
            return make_int(result);
        }
        return make_float(pow(as_double(v[0]), as_double(v[1])));
    }
    if (strcmp(name, "rootcheck") == 0) {              /* square root */
        need_args(name, argc, 1, 1, line);
        need_number(v[0], name, line);
        if (as_double(v[0]) < 0) runtime_error(line, "rootcheck() of a negative number");
        return make_float(sqrt(as_double(v[0])));
    }
    if (strcmp(name, "lowkey") == 0 || strcmp(name, "highkey") == 0) {   /* min / max */
        int want_max = name[0] == 'h';
        Value **items = v;
        int count = argc;
        if (argc == 1 && v[0]->type == V_LIST) { items = v[0]->as.list->items; count = v[0]->as.list->count; }
        if (count < 1) runtime_error(line, "%s() needs at least one value", name);
        Value *best = items[0];
        for (int i = 0; i < count; ++i) {
            need_number(items[i], name, line);
            double x = as_double(items[i]), b = as_double(best);
            if (want_max ? x > b : x < b) best = items[i];
        }
        return copy_value(best);
    }
    if (strcmp(name, "shout") == 0 || strcmp(name, "chill") == 0) {      /* upper / lower */
        need_args(name, argc, 1, 1, line);
        need_type(v[0], V_TEXT, name, line);
        Value *out = make_text(v[0]->as.s);
        for (char *p = out->as.s; *p; ++p)
            if (name[0] == 's' && *p >= 'a' && *p <= 'z') *p = (char)(*p - 'a' + 'A');
            else if (name[0] == 'c' && *p >= 'A' && *p <= 'Z') *p = (char)(*p - 'A' + 'a');
        return out;
    }
    if (strcmp(name, "has_receipts") == 0) {           /* substring test */
        need_args(name, argc, 2, 2, line);
        need_type(v[0], V_TEXT, name, line);
        need_type(v[1], V_TEXT, name, line);
        return make_bool(strstr(v[0]->as.s, v[1]->as.s) != NULL);
    }
    if (strcmp(name, "vibecheck") == 0) {              /* type name as text */
        need_args(name, argc, 1, 1, line);
        return make_text(type_name(v[0]));
    }
    if (strcmp(name, "no_cap") == 0) {                 /* assertion */
        need_args(name, argc, 1, 2, line);
        need_type(v[0], V_BOOL, name, line);
        if (!v[0]->as.b)
            runtime_error(line, "no_cap failed%s%s", argc == 2 ? ": " : "", argc == 2 ? show(v[1]) : "");
        return new_value(V_NOVALUE);
    }
    if (strcmp(name, "rank") == 0 || strcmp(name, "rank_down") == 0) {
        need_args(name, argc, 1, 1, line);
        need_type(v[0], V_LIST, name, line);
        return sorted_copy(v[0], strcmp(name, "rank_down") == 0, name, line);
    }
    if (strcmp(name, "zam") == 0) {                    /* shuffle a copy */
        need_args(name, argc, 1, 1, line);
        need_type(v[0], V_LIST, name, line);
        Value *out = copy_value(v[0]);
        List *l = out->as.list;
        for (int i = l->count - 1; i > 0; --i) {
            int j = (int)(next_random() % (unsigned long long)(i + 1));
            Value *t = l->items[i]; l->items[i] = l->items[j]; l->items[j] = t;
        }
        return out;
    }
    if (strcmp(name, "flip") == 0) {                   /* reversed copy */
        need_args(name, argc, 1, 1, line);
        need_type(v[0], V_LIST, name, line);
        int n = v[0]->as.list->count;
        Value *out = make_list(n);
        for (int i = 0; i < n; ++i) out->as.list->items[i] = copy_value(v[0]->as.list->items[n - 1 - i]);
        return out;
    }
    if (strcmp(name, "oneofone") == 0) {               /* remove duplicates */
        need_args(name, argc, 1, 1, line);
        need_type(v[0], V_LIST, name, line);
        List *in = v[0]->as.list;
        Value *out = make_list(in->count);
        int n = 0;
        for (int i = 0; i < in->count; ++i) {
            int seen = 0;
            for (int j = 0; j < n && !seen; ++j) seen = values_equal(out->as.list->items[j], in->items[i]);
            if (!seen) out->as.list->items[n++] = copy_value(in->items[i]);
        }
        out->as.list->count = n;
        return out;
    }
    if (strcmp(name, "tally") == 0 || strcmp(name, "locate") == 0) {     /* count / find */
        need_args(name, argc, 2, 2, line);
        need_type(v[0], V_LIST, name, line);
        int count = 0;
        for (int i = 0; i < v[0]->as.list->count; ++i) {
            if (!values_equal(v[0]->as.list->items[i], v[1])) continue;
            if (name[0] == 'l') return make_int(i);
            ++count;
        }
        return name[0] == 'l' ? new_value(V_GHOST) : make_int(count);
    }
    if (strcmp(name, "linkup") == 0) {                 /* join text */
        need_args(name, argc, 2, 2, line);
        need_type(v[0], V_LIST, name, line);
        need_type(v[1], V_TEXT, name, line);
        char *buf = NULL;
        size_t len = 0, cap = 0;
        append(&buf, &len, &cap, "");
        for (int i = 0; i < v[0]->as.list->count; ++i) {
            need_type(v[0]->as.list->items[i], V_TEXT, name, line);
            if (i) append(&buf, &len, &cap, v[1]->as.s);
            append(&buf, &len, &cap, v[0]->as.list->items[i]->as.s);
        }
        Value *out = new_value(V_TEXT);
        out->as.s = buf;
        return out;
    }
    if (strcmp(name, "breakdown") == 0) {              /* split text */
        need_args(name, argc, 2, 2, line);
        need_type(v[0], V_TEXT, name, line);
        need_type(v[1], V_TEXT, name, line);
        const char *sep = v[1]->as.s;
        size_t seplen = strlen(sep);
        if (seplen == 0) runtime_error(line, "breakdown() separator cannot be empty");
        int count = 1;
        for (const char *p = v[0]->as.s; (p = strstr(p, sep)); p += seplen) ++count;
        Value *out = make_list(count);
        const char *start = v[0]->as.s;
        for (int i = 0; i < count; ++i) {
            const char *end = (i < count - 1) ? strstr(start, sep) : start + strlen(start);
            Value *piece = new_value(V_TEXT);
            piece->as.s = xmalloc((size_t)(end - start) + 1);
            memcpy(piece->as.s, start, (size_t)(end - start));
            out->as.list->items[i] = piece;
            start = end + seplen;
        }
        return out;
    }
    runtime_error(line, "unknown built-in '%s'", name);
    return NULL;
}

/* ================================================================== */
/* EXPRESSION EVALUATION                                               */
/* ================================================================== */

/* Nodes that name a storage place (can be assigned, or passed to $). */
static int is_storage(Node *n)
{
    switch (n->kind) {
    case N_NAME: case N_ARROW: return 1;
    case N_INDEX: case N_MEMBER: return is_storage(n->a);
    default: return 0;
    }
}

static int need_bool(Value *v, const char *where, int line)
{
    if (v->type != V_BOOL)
        runtime_error(line, "%s needs nocap/cap (a Boolean), got %s", where, type_name(v));
    return v->as.b;
}

static Value *arithmetic(int op, Value *a, Value *b, int line)
{
    static const char *names[] = { "gain", "lose", "scale", "ratio", "crumbs" };
    int k = op == TOK_PLUS ? 0 : op == TOK_MINUS ? 1 : op == TOK_STAR ? 2 : op == TOK_SLASH ? 3 : 4;
    if (!is_number(a) || !is_number(b))
        runtime_error(line, "'%s' needs numbers, got %s and %s", names[k], type_name(a), type_name(b));
    if (a->type == V_INT && b->type == V_INT) {
        long long x = a->as.i, y = b->as.i, r = 0;
        int overflow = 0;
        switch (op) {
        case TOK_PLUS: overflow = __builtin_add_overflow(x, y, &r); break;
        case TOK_MINUS: overflow = __builtin_sub_overflow(x, y, &r); break;
        case TOK_STAR: overflow = __builtin_mul_overflow(x, y, &r); break;
        case TOK_SLASH:
        case TOK_PERCENT:
            if (y == 0) runtime_error(line, "division by zero");
            if (x == -9223372036854775807LL - 1 && y == -1) overflow = 1;
            else r = op == TOK_SLASH ? x / y : x % y;   /* integer division, like C */
            break;
        }
        if (overflow) runtime_error(line, "integer overflow in '%s'", names[k]);
        return make_int(r);
    }
    double x = as_double(a), y = as_double(b);
    switch (op) {
    case TOK_PLUS: return make_float(x + y);
    case TOK_MINUS: return make_float(x - y);
    case TOK_STAR: return make_float(x * y);
    case TOK_SLASH:
        if (y == 0) runtime_error(line, "division by zero");
        return make_float(x / y);
    default:
        if (y == 0) runtime_error(line, "division by zero");
        return make_float(fmod(x, y));
    }
}

static Value *compare(int op, Value *a, Value *b, int line)
{
    if (op == TOK_EQ) return make_bool(values_equal(a, b));
    if (op == TOK_NE) return make_bool(!values_equal(a, b));
    int c;
    if (is_number(a) && is_number(b)) {
        double x = as_double(a), y = as_double(b);
        if (a->type == V_INT && b->type == V_INT) c = (a->as.i > b->as.i) - (a->as.i < b->as.i);
        else c = (x > y) - (x < y);
    } else if (a->type == V_TEXT && b->type == V_TEXT) {
        c = strcmp(a->as.s, b->as.s);
    } else {
        runtime_error(line, "cannot compare %s with %s", type_name(a), type_name(b));
        return NULL;
    }
    switch (op) {
    case TOK_LT: return make_bool(c < 0);
    case TOK_LE: return make_bool(c <= 0);
    case TOK_GT: return make_bool(c > 0);
    default: return make_bool(c >= 0);
    }
}

static Club *qualified_club(const char *name, int line)
{
    Club *c = find_club(name);
    if (!c) runtime_error(line, "unknown club '%s'", name);
    return c;
}

static Value *eval_call(Node *n, Ctx *cx)
{
    Node *callee = n->a;
    NodeList *args = n->list;
    switch (callee->kind) {
    case N_NAME: {
        const char *name = callee->name;
        if (is_builtin(name)) {
            Value **values = xmalloc((size_t)(args->count ? args->count : 1) * sizeof(Value *));
            for (int i = 0; i < args->count; ++i) values[i] = eval(args->items[i], cx);
            return call_builtin(name, values, args->count, n->line);
        }
        Node *fn = find_function(name);
        if (fn) return call_function(fn, args, cx, n->line);
        Club *club = find_club(name);
        if (club) return construct(club, args, cx, n->line);
        runtime_error(n->line, "unknown function '%s'", name);
    }
    case N_MEMBER: {                       /* alex.method(...) */
        Value *receiver = eval_ref(callee->a, cx);
        if (receiver->type != V_MEMBER)
            runtime_error(n->line, "cannot call method '%s' on a %s value", callee->name, type_name(receiver));
        return call_method(receiver, receiver->as.member->club, callee->name, args, 1, cx, n->line);
    }
    case N_QUALIFIED: {                    /* alex.Parent::method(...) */
        Value *receiver = eval_ref(callee->a, cx);
        return call_method(receiver, qualified_club(callee->name2, n->line), callee->name, args, 0, cx, n->line);
    }
    case N_ARROW:                          /* ts->method(...) */
        return call_method(cx->self, cx->club, callee->name, args, 1, cx, n->line);
    case N_ARROW_QUALIFIED:                /* ts->Parent::method(...) */
        return call_method(cx->self, qualified_club(callee->name2, n->line), callee->name, args, 0, cx, n->line);
    default:
        runtime_error(n->line, "this expression cannot be called");
    }
    return NULL;
}

/* Returns the storage of a variable / field / element, so it can be
 * changed in place. For any other expression returns a temporary value. */
static Value *eval_ref(Node *n, Ctx *cx)
{
    switch (n->kind) {
    case N_NAME: {
        Var *var = find_var(cx->scope, n->name);
        if (!var) {
            if (is_builtin(n->name) || find_function(n->name) || find_club(n->name))
                runtime_error(n->line, "'%s' is a function; call it with ( )", n->name);
            runtime_error(n->line, "'%s' is not declared (use let)", n->name);
        }
        return var->slot;
    }
    case N_INDEX: {
        Value *base = eval_ref(n->a, cx);
        Value *index = eval(n->b, cx);
        if (base->type != V_LIST) runtime_error(n->line, "only lists can be indexed, got %s", type_name(base));
        if (index->type != V_INT) runtime_error(n->line, "list index must be an int, got %s", type_name(index));
        if (index->as.i < 0 || index->as.i >= base->as.list->count)
            runtime_error(n->line, "list index %lld is out of range (size %d)", index->as.i, base->as.list->count);
        return base->as.list->items[index->as.i];
    }
    case N_MEMBER: {
        Value *base = eval_ref(n->a, cx);
        if (base->type != V_MEMBER)
            runtime_error(n->line, "cannot read field '%s' of a %s value", n->name, type_name(base));
        return field_slot(base, base->as.member->club, n->name, cx, n->line);
    }
    case N_ARROW:
        return field_slot(cx->self, cx->club, n->name, cx, n->line);
    case N_QUALIFIED: case N_ARROW_QUALIFIED:
        runtime_error(n->line, "Parent::name can only be used to call a method");
    default:
        return eval_any(n, cx);
    }
    return NULL;
}

/* Evaluate an expression that may be a no-value call (statement use). */
static Value *eval_any(Node *n, Ctx *cx)
{
    switch (n->kind) {
    case N_INT: return make_int(n->ival);
    case N_FLOAT: return make_float(n->fval);
    case N_TEXT: return make_text(n->name);
    case N_BOOL: return make_bool((int)n->ival);
    case N_GHOST: return new_value(V_GHOST);
    case N_LIST: {
        Value *out = make_list(n->list->count);
        for (int i = 0; i < n->list->count; ++i) out->as.list->items[i] = eval(n->list->items[i], cx);
        return out;
    }
    case N_NAME: case N_INDEX: case N_MEMBER: case N_ARROW:
        return copy_value(eval_ref(n, cx));
    case N_BINARY: {
        Value *a = eval(n->a, cx), *b = eval(n->b, cx);
        if (n->op == TOK_PLUS || n->op == TOK_MINUS || n->op == TOK_STAR ||
            n->op == TOK_SLASH || n->op == TOK_PERCENT)
            return arithmetic(n->op, a, b, n->line);
        return compare(n->op, a, b, n->line);
    }
    case N_AND:                             /* short-circuit: skip right if left is cap */
        if (!need_bool(eval(n->a, cx), "'^^'", n->line)) return make_bool(0);
        return make_bool(need_bool(eval(n->b, cx), "'^^'", n->line));
    case N_OR:                              /* short-circuit: skip right if left is nocap */
        if (need_bool(eval(n->a, cx), "'||'", n->line)) return make_bool(1);
        return make_bool(need_bool(eval(n->b, cx), "'||'", n->line));
    case N_NOT:
        return make_bool(!need_bool(eval(n->a, cx), "'~'", n->line));
    case N_NEG: {
        Value *v = eval(n->a, cx);
        if (v->type == V_INT) {
            if (v->as.i == -9223372036854775807LL - 1) runtime_error(n->line, "integer overflow in negation");
            return make_int(-v->as.i);
        }
        if (v->type == V_FLOAT) return make_float(-v->as.f);
        runtime_error(n->line, "negation needs a number, got %s", type_name(v));
    }
    case N_CALL:
        return eval_call(n, cx);
    case N_ASSIGN_COND: {
        Var *var = find_var(cx->scope, n->name);
        if (!var) runtime_error(n->line, "'%s' is not declared (use let)", n->name);
        Value *v = eval(n->a, cx);
        destroy_value(var->slot);
        *var->slot = *v;
        return copy_value(v);
    }
    case N_QUALIFIED: case N_ARROW_QUALIFIED:
        return eval_ref(n, cx);
    default:
        runtime_error(n->line, "internal error: unknown expression");
    }
    return NULL;
}

/* Evaluate an expression whose value is needed. */
static Value *eval(Node *n, Ctx *cx)
{
    Value *v = eval_any(n, cx);
    if (v->type == V_NOVALUE)
        runtime_error(n->line, "this function call does not return a value");
    return v;
}

/* ================================================================== */
/* STATEMENT EXECUTION                                                 */
/* ================================================================== */

/* Each { } block gets its own scope (Decision 105). */
static Flow exec_block(Node *block, Ctx *cx)
{
    Scope scope = { NULL, cx->scope };
    Ctx inner = { &scope, cx->club, cx->self };
    Flow flow = F_NORMAL;
    for (int i = 0; i < block->list->count && flow == F_NORMAL; ++i)
        flow = exec(block->list->items[i], &inner);
    leave_scope(&scope);
    return flow;
}

static Flow exec(Node *n, Ctx *cx)
{
    switch (n->kind) {
    case S_LET:
        declare(cx->scope, n->name, eval(n->a, cx), 1, n->line);
        return F_NORMAL;

    case S_ASSIGN: {
        Value *slot = eval_ref(n->a, cx);
        Value *v = eval(n->b, cx);
        if (n->op != TOK_ASSIGN) v = arithmetic(n->op, slot, v, n->line);  /* gainup etc. */
        destroy_value(slot);            /* the old value is replaced */
        *slot = *v;
        return F_NORMAL;
    }

    case S_EXPR:
        eval_any(n->a, cx);
        return F_NORMAL;

    case S_IF:
        while (n) {
            if (n->kind == S_BLOCK) return exec_block(n, cx);          /* ydk */
            if (need_bool(eval(n->a, cx), "an iyk/iyak condition", n->line))
                return exec_block(n->b, cx);
            n = n->c;                                                  /* next iyak/ydk */
        }
        return F_NORMAL;

    case S_WHILE:
        while (need_bool(eval(n->a, cx), "a grind condition", n->line)) {
            Flow flow = exec_block(n->b, cx);
            if (flow == F_BREAK) break;
            if (flow == F_RETURN) return flow;
        }
        return F_NORMAL;

    case S_FOR: {
        Value *items = eval(n->a, cx);
        if (items->type != V_LIST)
            runtime_error(n->line, "bet can only loop over a list or range(), got %s", type_name(items));
        for (int i = 0; i < items->as.list->count; ++i) {
            Scope loop_scope = { NULL, cx->scope };
            Ctx inner = { &loop_scope, cx->club, cx->self };
            declare(&loop_scope, n->name, copy_value(items->as.list->items[i]), 1, n->line);
            Flow flow = exec_block(n->b, &inner);
            leave_scope(&loop_scope);
            if (flow == F_BREAK) break;
            if (flow == F_RETURN) return flow;
        }
        return F_NORMAL;
    }

    case S_BREAK: return F_BREAK;
    case S_CONTINUE: return F_CONTINUE;

    case S_RETURN:
        return_value = eval(n->a, cx);
        return F_RETURN;

    case S_BLOCK:
        return exec_block(n, cx);

    case D_FUNC: case D_CLUB:
        return F_NORMAL;                /* already registered before running */

    default:
        runtime_error(n->line, "internal error: unknown statement");
    }
    return F_NORMAL;
}

/* Register functions and clubs first, then run the top-level statements. */
static void run_program(Node *program)
{
    NodeList *items = program->list;
    functions = xmalloc((size_t)(items->count ? items->count : 1) * sizeof(Node *));
    for (int i = 0; i < items->count; ++i) {
        Node *it = items->items[i];
        if (it->kind == D_FUNC) {
            if (find_function(it->name) || find_club(it->name))
                runtime_error(it->line, "'%s' is already declared", it->name);
            functions[function_count++] = it;
        } else if (it->kind == D_CLUB) {
            register_club(it);
        }
    }
    Ctx cx = { &global_scope, NULL, NULL };
    for (int i = 0; i < items->count; ++i)
        exec(items->items[i], &cx);
    leave_scope(&global_scope);         /* top-level members are cleaned up at the end */
}

int main(int argc, char **argv)
{
    if (argc > 3) {
        fprintf(stderr, "Usage: %s [input_file [output_file]]\n", argv[0]);
        return 2;
    }
    const char *input_path = argc > 1 ? argv[1] : "2207003_input.txt";
    const char *output_path = argc > 2 ? argv[2] : "output.txt";
    if (strcmp(input_path, output_path) == 0) {
        fputs("Input and output filenames must differ.\n", stderr);
        return 2;
    }
    yyin = fopen(input_path, "rb");
    if (!yyin) { perror(input_path); return 2; }
    output_file = fopen(output_path, "wb");
    if (!output_file) { perror(output_path); return 2; }

    if (yyparse() != 0) report_error("SYNTAX ERROR", yylloc.first_line, "could not parse the program");
    fclose(yyin);
    if (semantic_errors) {
        fprintf(stderr, "%d semantic error(s); the program was not run.\n", semantic_errors);
        fclose(output_file);
        return 1;
    }
    run_program(program_root);
    fclose(output_file);
    fprintf(stderr, "\n[Z++] Program finished. Output written to %s\n", output_path);
    return 0;
}
