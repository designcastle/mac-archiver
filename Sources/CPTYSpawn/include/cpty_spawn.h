#ifndef CPTY_SPAWN_H
#define CPTY_SPAWN_H

#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Spawns `executable` in a new session with a controlling pseudo-terminal.
/// Returns 0 on success, or an errno value on failure.
int cpty_spawn(
    const char *executable,
    char *const argv[],
    const char *working_dir,
    int redirect_stdout_null,
    int *out_master_fd,
    pid_t *out_pid
);

/// Sends `sig` to the spawned process group (`-pid`).
void cpty_kill_group(pid_t pid, int sig);

/// Polls `pid` with WNOHANG. Returns 0 on success, or errno on error.
/// Sets *out_exited to 1 if process has exited, 0 otherwise.
int cpty_wait_nonblocking(pid_t pid, int *out_exited, int *out_exit_code);

#ifdef __cplusplus
}
#endif

#endif /* CPTY_SPAWN_H */
