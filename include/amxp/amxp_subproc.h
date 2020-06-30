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


#if !defined(__AMXP_SUBPROC_H__)
#define __AMXP_SUBPROC_H__

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef __AMXC_LLIST_H__
#pragma GCC error "include <amxc/amxc_llist.h> before <amxp/amxp_subproc.h>"
#endif

#include <sys/types.h>
#include <amxp/amxp_signal.h>

#define AMXP_SUBPROC_FD_PARENT 0
#define AMXP_SUBPROC_FD_CHILD  1

typedef struct _subproc_t {
    amxc_llist_it_t it;
    pid_t pid;              /**< The PID of the process */
    bool is_running;        /**< True if the process is currently running */
    int fd[3][2];           /**< fd pairs for FILENO_STDIN, FILENO_STDOUT, FILENO_STDERR,
                                 parent end (0) and child end (1) */
    amxp_signal_mngr_t *sigmngr;
    int status;
} amxp_subproc_t;

int amxp_subproc_new(amxp_subproc_t **subproc);

int amxp_subproc_delete(amxp_subproc_t **subproc);

int amxp_subproc_open_fd(amxp_subproc_t *subproc, int requested);

int amxp_subproc_vstart(amxp_subproc_t * const subproc,
                        char **argv);


int amxp_subproc_start(amxp_subproc_t * const subproc,
                       char *cmd,
                       ...);

int amxp_subproc_kill(const amxp_subproc_t * const subproc, const int sig);

int amxp_subproc_wait(amxp_subproc_t *subproc, int timeout_sec);

int amxp_subproc_vstart_wait(amxp_subproc_t *subproc, int timeout_msec, char **cmd);

int amxp_subproc_start_wait(amxp_subproc_t *subproc, int timeout_msec, char *cmd, ...);

amxp_subproc_t *amxp_subproc_find(const int pid);

pid_t amxp_subproc_get_pid(const amxp_subproc_t * const subproc);

amxp_signal_mngr_t *amxp_subproc_get_sigmngr(const amxp_subproc_t * const subproc);

bool amxp_subproc_is_running(const amxp_subproc_t * const subproc);

int amxp_subproc_ifexited(amxp_subproc_t *subproc);

int amxp_subproc_ifsignaled(amxp_subproc_t *subproc);

int amxp_subproc_get_exitstatus(amxp_subproc_t *subproc);

int amxp_subproc_get_termsig(amxp_subproc_t *subproc);

#ifdef __cplusplus
}
#endif

#endif // __AMXP_SUBPROC_H__
