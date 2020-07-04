/****************************************************************************
**
** Copyright (c) 2020 SoftAtHome
**
** Redistribution and use in source and binary forms, with or
** without modification, are permitted provided that the following
** conditions are met:
**
** 1. Redistributions of source code must retain the above copyright
** notice, this list of conditions and the following disclaimer.
**
** 2. Redistributions in binary form must reproduce the above
** copyright notice, this list of conditions and the following
** disclaimer in the documentation and/or other materials provided
** with the distribution.
**
** Subject to the terms and conditions of this license, each
** copyright holder and contributor hereby grants to those receiving
** rights under this license a perpetual, worldwide, non-exclusive,
** no-charge, royalty-free, irrevocable (except for failure to
** satisfy the conditions of this license) patent license to make,
** have made, use, offer to sell, sell, import, and otherwise
** transfer this software, where such license applies only to those
** patent claims, already acquired or hereafter acquired, licensable
** by such copyright holder or contributor that are necessarily
** infringed by:
**
** (a) their Contribution(s) (the licensed copyrights of copyright
** holders and non-copyrightable additions of contributors, in
** source or binary form) alone; or
**
** (b) combination of their Contribution(s) with the work of
** authorship to which such Contribution(s) was added by such
** copyright holder or contributor, if, at the time the Contribution
** is added, such addition causes such combination to be necessarily
** infringed. The patent license shall not apply to any other
** combinations which include the Contribution.
**
** Except as expressly stated above, no rights or licenses from any
** copyright holder or contributor is granted under this license,
** whether expressly, by implication, estoppel or otherwise.
**
** DISCLAIMER
**
** THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND
** CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES,
** INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
** MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
** DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDERS OR
** CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
** SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
** LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF
** USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED
** AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
** LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN
** ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
** POSSIBILITY OF SUCH DAMAGE.
**
****************************************************************************/
%define api.pure full
%locations
%defines
%define parse.error verbose
%parse-param {void *ctx}
%lex-param {void *ctx}

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <dlfcn.h>
#include <amxc/amxc.h>

#include "amxp_expr_priv.h"
#include "amxp_expr.tab.h"

%}


%union
{
  int64_t integer;
  amxp_txt_t cptr;
  bool boolean;
  amxc_var_t value;
  amxc_var_t *ptrval;
  amxc_string_t *ptrstr;
}

%token <boolean> EOF_TOKEN
%token <cptr>    MULTILINECOMMENT

%token <cptr>    STRING
%token <cptr>    TEXT
%token <boolean> BOOL
%token <integer> DIGIT

%token <integer> COMPERATOR
%token OPENBRACKET CLOSEBRACKET

%type <boolean> stream
%type <value>   value
%type <ptrval>  field oneof
%type <boolean> expr conditional_expr fields
%type <boolean> logical_or_expr logical_and_expr primary compare
%type <ptrstr>  path

%left LAND LOR LNOT

%{
    int yylex(YYSTYPE* lvalp, YYLTYPE* llocp, void * yyscanner);
    void yyerror(YYLTYPE* locp, void* scanner, const char* err);
    void yywarning(YYLTYPE* locp, void* scanner, const char* err);
    amxp_expr_t *yyget_extra ( void * yyscanner );

    void yyerror(YYLTYPE* locp, void* scanner, const char* err) {
        amxp_expr_t *context = (amxp_expr_t *)yyget_extra(scanner);
        amxp_expr_printf("ERROR (%s@%d) - %s\n", 
                         err,
                         locp->first_line,
                         amxc_string_get(&context->msg, 0));
        amxc_string_clean(&context->msg);
    }

    void yywarning(YYLTYPE* locp, void* scanner, const char* err) {
        amxp_expr_t *context = (amxp_expr_t *)yyget_extra(scanner);
        amxp_expr_printf("WARNING (%s@%d) - %s\n",
                         err, 
                         locp->first_line,
                         amxc_string_get(&context->msg, 0));
        amxc_string_clean(&context->msg);
    }

    #define scanner x->scanner
    #define parser_ctx ((amxp_expr_t *)yyget_extra(ctx))
    #define YY_ASSERT_ACTION(c,m,a) if(c) { yyerror(&yylloc, ctx, m); a; YYERROR; }
    #define YY_ASSERT(c,m) if(c) { yyerror(&yylloc, ctx, m); YYERROR; }
    #define YY_WARNING(c,m) if(c) { yywarning(&yylloc, ctx, m); }
    #define NOOP
%}

%start stream

%%

stream
  : expr ';' { parser_ctx->result = $1; }
  | EOF_TOKEN { parser_ctx->result = false; }
  ;

expr: /* empty */ { $$ = true; }
    | conditional_expr
    ;

conditional_expr
    : logical_or_expr
    ;

logical_or_expr
    : logical_and_expr
    | logical_or_expr LOR logical_and_expr  { 
        $$ = ($1 || $3);
      }
    ;

logical_and_expr
    : primary
    | logical_and_expr LAND primary { 
        $$ = ($1 && $3);
      }
    ;

primary
    : compare
    | OPENBRACKET expr CLOSEBRACKET {
        $$ = $2;
      }
    | value {
        $$ = amxc_var_dyncast(bool, &$1);
        amxc_var_clean(&$1);
      }
    | LNOT primary {
        $$ = !($2);
      }
    | fields
    ;

compare
    : value COMPERATOR value {
        $$ = amxp_expr_compare(parser_ctx, &$1, &$3, $2);
        amxc_var_clean(&$1);
        amxc_var_clean(&$3);
      }
    | value COMPERATOR field {
        if (amxc_var_is_null($3)) {
          $$ = false;
        } else {
          $$ = amxp_expr_compare(parser_ctx, &$1, $3, $2);
        }
        amxc_var_clean(&$1);
        amxc_var_delete(&$3);
      }
    | field COMPERATOR value {
        if (amxc_var_is_null($1)) {
          $$ = false;
        } else {
          $$ = amxp_expr_compare(parser_ctx, $1, &$3, $2);
        }
        amxc_var_clean(&$3);
        amxc_var_delete(&$1);
      }
    | field COMPERATOR field {
        if (amxc_var_is_null($1) || amxc_var_is_null($3)) {
          $$ = false;
        } else {
          $$ = amxp_expr_compare(parser_ctx, $1, $3, $2);
        }
        amxc_var_delete(&$1);
        amxc_var_delete(&$3);
      }
    ;

value
    : TEXT { 
        $1.txt[$1.length] = 0;
        amxc_string_t txt;
        amxc_string_init(&txt, 0);
        amxc_string_push_buffer(&txt, $1.txt, $1.length + 1);
        amxc_string_trim(&txt, NULL);
        amxc_var_init(&$$); 
        amxc_var_set(cstring_t, &$$, amxc_string_take_buffer(&txt)); 
      }
    | DIGIT { 
        amxc_var_init(&$$);
        amxc_var_set(int64_t, &$$, $1);
      }
    | BOOL { 
        amxc_var_init(&$$);
        amxc_var_set(bool, &$$, $1);
      }
    ;

field
    : path {
        amxc_var_new(&$$);
        amxp_expr_get_field(parser_ctx, $$, amxc_string_get($1,0));
        amxc_llist_append(&parser_ctx->fields, &$$->lit);
        amxc_string_delete(&$1);
      }
    | OPENBRACKET oneof CLOSEBRACKET {
        if (!amxc_var_is_null($2)) {
          parser_ctx->status = 0;
          amxc_string_clean(&parser_ctx->msg);
        }
        $$ = $2;
        amxc_llist_append(&parser_ctx->fields, &$$->lit);
      }
    ;

oneof
    : oneof LOR field  {
        if (amxc_var_is_null($1)) {
          $$ = $3;
          amxc_var_delete(&$1);
        } else {
          $$ = $1;
          amxc_var_delete(&$3);
        }
      }
    | field {
        $$ = $1;
      }
    ;

fields
    : field fields {
        if (amxc_var_is_null($1)) {
          $$ = false;
        } else {
          $$ = amxc_var_dyncast(bool, $1) && $2;
        }
        amxc_var_delete(&$1);
      }
    | field {
        if (amxc_var_is_null($1)) {
          $$ = false;
        } else {
          $$ = amxc_var_dyncast(bool, $1);
        }
        amxc_var_delete(&$1);
      }
    ;

path
  : path '.' STRING  {
      $3.txt[$3.length] = 0;
      amxc_string_appendf($1, ".%s", $3.txt);
    }
  | path '.' DIGIT {
      amxc_string_appendf($1, ".%" PRId64, $3);
    }
  | STRING {
      amxc_string_new(&$$,0);
      $1.txt[$1.length] = 0;
      amxc_string_appendf($$, "%s", $1.txt);
    }
  ;

%%
