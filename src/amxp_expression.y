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
#include <stdlib.h>
#include <stdio.h>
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
  amxc_var_t *ptrval;
  amxc_string_t *ptrstr;
  amxp_expr_comp_t comp;
}

%token <boolean> EOF_TOKEN
%token <cptr>    MULTILINECOMMENT

%token <cptr>    STRING
%token <cptr>    TEXT
%token <cptr>    FIELD
%token <boolean> BOOL
%token <integer> DIGIT

%token <comp> COMPERATOR
%token <integer> ONE_OF

%type <boolean> stream
%type <ptrval>  value list_end
%type <boolean> expr conditional_expr
%type <boolean> logical_or_expr logical_and_expr primary boolean 
%type <ptrstr>  path
%type <cptr>    function_header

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
    : '(' expr ')' {
        $$ = $2;
      }
    | LNOT primary {
        $$ = !($2);
      }
    | boolean 
    | boolean primary {
        $$ = $1 && $2;
      }
    | value COMPERATOR value {
        if (amxc_var_is_null($1) || amxc_var_is_null($3)) {
          $$ = false;
        } else {
          $$ = amxp_expr_compare(parser_ctx, $1, $3, $2);
        }
        amxc_var_delete(&$1);
        amxc_var_delete(&$3);
      }
    | function_header '(' list_values ')' {
        amxc_var_t *args = parser_ctx->composite;
        if (args->lit.llist != NULL) {
          parser_ctx->composite = amxc_container_of(args->lit.llist, amxc_var_t, data);
        } else {
          parser_ctx->composite = NULL;
        }
        amxc_llist_it_take(&args->lit);
        $$ = amxp_expr_call_bool_func(parser_ctx, $1.txt, args);
        amxc_var_delete(&args);
      }
    ;

boolean
    : BOOL
    | path {
        amxp_expr_status_t status = amxp_expr_status_ok;
        amxc_var_t temp;
        amxc_var_init(&temp);
        status = amxp_expr_get_field(parser_ctx, &temp, amxc_string_get($1,0));
        $$ = false;
        if (status == amxp_expr_status_ok &&
            amxc_var_type_of(&temp) == AMXC_VAR_ID_BOOL) {
          $$ = amxc_var_constcast(bool, &temp);
        }
        amxc_var_clean(&temp);
        amxc_string_delete(&$1);
      }
    ;

value
    : TEXT { 
        $1.txt[$1.length] = 0;
        amxc_string_t txt;
        amxc_string_init(&txt, 0);
        amxc_string_push_buffer(&txt, $1.txt, $1.length + 1);
        amxc_string_trim(&txt, NULL);
        amxc_var_new(&$$); 
        amxc_var_set(cstring_t, $$, amxc_string_take_buffer(&txt));
        amxc_llist_append(&parser_ctx->fields, &$$->lit);
      }
    | DIGIT { 
        amxc_var_new(&$$);
        amxc_var_set(int64_t, $$, $1);
        amxc_llist_append(&parser_ctx->fields, &$$->lit);
      }
    | BOOL { 
        amxc_var_new(&$$);
        amxc_var_set(bool, $$, $1);
        amxc_llist_append(&parser_ctx->fields, &$$->lit);
      }
    | path {
        amxp_expr_status_t status = amxp_expr_status_ok;
        amxc_var_new(&$$);
        status = amxp_expr_get_field(parser_ctx, $$, amxc_string_get($1,0));
        if (status == amxp_expr_status_ok) {
          amxc_llist_append(&parser_ctx->fields, &$$->lit);
        } else {
          amxc_var_delete(&$$);
        }
        amxc_string_delete(&$1);
      }
    | list_start list_values list_end {
        $$ = $3;
      }
    | function_header '(' list_values ')' {
        amxc_var_t *args = parser_ctx->composite;
        amxc_var_new(&$$);
        if (args->lit.llist != NULL) {
          parser_ctx->composite = amxc_container_of(args->lit.llist, amxc_var_t, data);
        } else {
          parser_ctx->composite = NULL;
        }
        amxc_llist_it_take(&args->lit);
        amxp_expr_call_value_func(parser_ctx, $1.txt, args, $$);
        amxc_var_delete(&args);
      }
    ;

function_header
    : STRING {
        $1.txt[$1.length] = 0;
        amxc_var_t *temp = parser_ctx->composite;
        amxc_var_new(&parser_ctx->composite);
        amxc_var_set_type(parser_ctx->composite, AMXC_VAR_ID_LIST);
        if (temp != NULL) {
          amxc_llist_append(&temp->data.vl, &parser_ctx->composite->lit);
        } else {
          amxc_llist_append(&parser_ctx->fields, &parser_ctx->composite->lit);
        }
        $$ = $1;
      }
    ;

list_start
    : '[' {
        amxc_var_t *temp = parser_ctx->composite;
        amxc_var_new(&parser_ctx->composite);
        amxc_var_set_type(parser_ctx->composite, AMXC_VAR_ID_LIST);
        if (temp != NULL) {
          amxc_llist_append(&temp->data.vl, &parser_ctx->composite->lit);
        } else {
          amxc_llist_append(&parser_ctx->fields, &parser_ctx->composite->lit);
        }
      }
    ;

list_values: 
    | list_values ',' value {
        if ($3 != NULL) {
          amxc_llist_append(&parser_ctx->composite->data.vl, (&$3->lit));
        }
      }
    | value {
        if ($1 != NULL) {
          amxc_llist_append(&parser_ctx->composite->data.vl, (&$1->lit));
        }
      }
    ;
  
list_end
    : ']' {
        $$ = parser_ctx->composite;
        if ($$->lit.llist != NULL) {
          parser_ctx->composite = amxc_container_of($$->lit.llist, amxc_var_t, data);
        } else {
          parser_ctx->composite = NULL;
        }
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
  | '.' STRING {
      amxc_string_new(&$$,0);
      $2.txt[$2.length] = 0;
      amxc_string_appendf($$, ".%s", $2.txt);
    }
  | '.' DIGIT {
      amxc_string_new(&$$,0);
      amxc_string_appendf($$, ".%" PRId64, $2);
    }
  | FIELD {
      amxc_string_new(&$$,0);
      $1.txt[$1.length] = 0;
      amxc_string_appendf($$, "%s", $1.txt);
    }
  ;

%%
