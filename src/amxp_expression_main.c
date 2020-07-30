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

#define _GNU_SOURCE
#include <sys/resource.h>

#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <regex.h>

#include <amxc/amxc.h>

#include "amxp_assert.h"
#include "amxp_expr_priv.h"
#include "amxp_expr.tab.h"

static ssize_t amxp_expr_string_reader(amxp_expr_t *expr,
                                       void *buf,
                                       size_t max_size) {
    ssize_t result = 0;
    result = amxc_rbuffer_read(&expr->rbuffer, buf, max_size);
    errno = 0;

    return result;
}

void amxp_expr_msg(amxp_expr_t *expr, const char *format, ...) {
    va_list args;
    va_start(args, format);
    amxc_string_vsetf(&expr->msg, format, args);
    va_end(args);
}

int amxp_expr_printf(const char *format, ...) {
    va_list args;
    va_start(args, format);
    vfprintf(stderr, format, args);
    va_end(args);
    return 0;
}

static bool amxp_expr_match_regexp(amxp_expr_t *expr,
                                   amxc_var_t *lvalue,
                                   amxc_var_t *rvalue) {
    bool retval = false;
    regex_t regexp;
    char *regexp_str = NULL;
    char *value_str = NULL;

    regexp_str = amxc_var_dyncast(cstring_t, rvalue);
    if(regexp_str == NULL) {
        expr->status = amxp_expr_status_invalid_regexp;
        goto exit;
    }

    value_str = amxc_var_dyncast(cstring_t, lvalue);
    if(value_str == NULL) {
        expr->status = amxp_expr_status_invalid_value;
        goto exit;
    }

    printf("regexp = %s\n", regexp_str);
    if(regcomp(&regexp, regexp_str, REG_EXTENDED) != 0) {
        expr->status = amxp_expr_status_invalid_regexp;
        goto exit;
    }

    if(regexec(&regexp, value_str, 0, NULL, 0) == 0) {
        retval = true;
    }

    regfree(&regexp);

exit:
    free(regexp_str);
    free(value_str);

    return retval;
}

static bool amxp_expr_string_compare(amxc_var_t *lvalue,
                                     amxc_var_t *rvalue,
                                     amxp_expr_comp_t comperator) {
    bool retval = false;
    char *lstr = amxc_var_dyncast(cstring_t, lvalue);
    char *rstr = amxc_var_dyncast(cstring_t, rvalue);
    int length = strlen(rstr);
    if(comperator == amxp_expr_comp_starts_with) {
        retval = strncmp(lstr, rstr, length) == 0;
    }

    free(lstr);
    free(rstr);
    return retval;
}

bool amxp_expr_comperator(int result, amxp_expr_comp_t type) {
    bool retval = false;
    switch(type) {
    case amxp_expr_comp_equal:
        retval = (result == 0);
        break;
    case amxp_expr_comp_not_equal:
        retval = (result != 0);
        break;
    case amxp_expr_comp_lesser:
        retval = (result < 0);
        break;
    case amxp_expr_comp_bigger:
        retval = (result > 0);
        break;
    case amxp_expr_comp_lesser_equal:
        retval = (result <= 0);
        break;
    case amxp_expr_comp_bigger_equal:
        retval = (result >= 0);
        break;
    default:
        break;
    }
    return retval;
}

bool amxp_expr_compare(amxp_expr_t *expr,
                       amxc_var_t *lvalue,
                       amxc_var_t *rvalue,
                       amxp_expr_comp_t comperator) {
    int result = 0;
    bool retval = false;

    switch(comperator) {
    case amxp_expr_comp_matches:
        retval = amxp_expr_match_regexp(expr, lvalue, rvalue);
        break;
    case amxp_expr_comp_starts_with:
        retval = amxp_expr_string_compare(lvalue, rvalue, comperator);
        break;
    default: {
        int amxc_rv = amxc_var_compare(lvalue, rvalue, &result);
        if(amxc_rv == 0) {
            retval = amxp_expr_comperator(result, comperator);
        } else {
            expr->status = amxp_expr_status_unknown_error;
        }
    }
    break;
    }

    if(expr->verify) {
        retval = true;
    }

    return retval;
}

amxp_expr_status_t amxp_expr_get_field(amxp_expr_t *expr,
                                       amxc_var_t *value,
                                       const char *path) {
    amxp_expr_status_t retval = amxp_expr_status_unknown_error;
    amxp_expr_get_field_t fn = expr->get_field;

    amxc_var_init(value);
    if(expr->verify) {
        amxc_var_set(bool, value, true);
        retval = amxp_expr_status_ok;
        goto exit;
    }

    if(fn != NULL) {
        retval = fn(expr, value, path, expr->priv);
    }

    if(amxc_var_is_null(value)) {
        retval = amxp_expr_status_field_not_found;
        expr->status = retval;
        amxp_expr_msg(expr, "Field not found - %s -", path);
    }

exit:
    return retval;
}

amxp_expr_status_t amxp_expr_new(amxp_expr_t **expr, const char *expression) {
    amxp_expr_status_t retval = amxp_expr_status_unknown_error;
    when_null(expr, exit);
    when_null(expression, exit);

    *expr = calloc(1, sizeof(amxp_expr_t));
    when_null((*expr), exit);

    retval = amxp_expr_init(*expr, expression);

exit:
    if((retval != 0) && (expr != NULL) && (*expr != NULL)) {
        amxp_expr_clean(*expr);
        free(*expr);
        *expr = NULL;
    }
    return retval;
}

void amxp_expr_delete(amxp_expr_t **expr) {
    when_null(expr, exit);
    when_null(*expr, exit);

    amxp_expr_clean(*expr);
    free(*expr);
    *expr = NULL;

exit:
    return;
}

amxp_expr_status_t amxp_expr_init(amxp_expr_t *expr,
                                  const char *expression) {
    amxp_expr_status_t retval = amxp_expr_status_unknown_error;
    when_null(expr, exit);
    expr->expression = NULL;

    when_null(expression, exit);
    expr->expression = strdup(expression);
    when_null(expr->expression, exit);

    amxc_rbuffer_init(&expr->rbuffer, 0);
    amxc_string_init(&expr->msg, 0);
    amxc_llist_init(&expr->fields);

    expr->status = 0;
    expr->verify = true;
    amxp_expr_eval(expr, &retval);
    expr->verify = false;

exit:
    if((retval != amxp_expr_status_ok) && (expr != NULL)) {
        free(expr->expression);
        expr->expression = NULL;
    }
    return retval;
}

void amxp_expr_clean(amxp_expr_t *expr) {
    when_null(expr, exit);

    free(expr->expression);
    expr->expression = NULL;

    amxc_rbuffer_clean(&expr->rbuffer);
    amxc_string_clean(&expr->msg);
    amxc_llist_clean(&expr->fields, variant_list_it_free);

exit:
    return;
}

bool amxp_expr_evaluate(amxp_expr_t *expr,
                        amxp_expr_get_field_t fn,
                        void *priv,
                        amxp_expr_status_t *status) {
    int yyparse_rv = 0;
    bool rv = false;
    int length = 0;
    when_null(expr, exit);

    expr->status = amxp_expr_status_ok;
    length = strlen(expr->expression);
    if(length == 0) {
        rv = true;
        goto exit;
    }
    amxc_rbuffer_write(&expr->rbuffer,
                       expr->expression,
                       length);
    if(expr->expression[length - 1] != ';') {
        amxc_rbuffer_write(&expr->rbuffer, ";", 2);
    }
    expr->reader = amxp_expr_string_reader;
    expr->get_field = fn;
    expr->priv = priv;
    expr->status = 0;

    amxp_expr_create_lex(expr);
    yyparse_rv = yyparse(expr->scanner);
    amxp_expr_destroy_lex(expr);
    amxc_llist_clean(&expr->fields, variant_list_it_free);

    if(yyparse_rv != 0) {
        expr->result = false;
        expr->status = amxp_expr_status_syntax_error;
    }

    amxc_rbuffer_clean(&expr->rbuffer);
    rv = expr->result;

exit:
    if((status != NULL) && (expr != NULL)) {
        *status = expr->status;
    }
    return rv;
}

bool amxp_expr_eval(amxp_expr_t *expr, amxp_expr_status_t *status) {
    return amxp_expr_evaluate(expr, NULL, NULL, status);
}

bool amxp_expr_eval_var(amxp_expr_t *expr,
                        const amxc_var_t * const data,
                        amxp_expr_status_t *status) {
    bool rv = false;
    when_null(data, exit);
    when_true(amxc_var_type_of(data) != AMXC_VAR_ID_HTABLE, exit);

    rv = amxp_expr_evaluate(expr, amxp_expr_get_field_var, (void *) data, status);

exit:
    return rv;
}

amxp_expr_status_t amxp_expr_get_field_var(AMXP_UNUSED amxp_expr_t *expr,
                                           amxc_var_t *value,
                                           const char *path,
                                           void *priv) {
    amxp_expr_status_t status = amxp_expr_status_unknown_error;
    amxc_var_t *data = (amxc_var_t *) priv;
    amxc_var_t *field = NULL;

    if(path && (path[0] == '.')) {
        field = amxc_var_get_path(data, path + 1, AMXC_VAR_FLAG_DEFAULT);
    } else {
        field = amxc_var_get_path(data, path, AMXC_VAR_FLAG_DEFAULT);
    }
    if(amxc_var_copy(value, field) == 0) {
        status = amxp_expr_status_ok;
    }

    return status;
}