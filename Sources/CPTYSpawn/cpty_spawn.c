#include "cpty_spawn.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>
#include <util.h>

int cpty_spawn(
    const char *executable,
    char *const argv[],
    const char *working_dir,
    int redirect_stdout_null,
    int *out_master_fd,
    pid_t *out_pid
) {
    if (!executable || !argv || !out_master_fd || !out_pid) {
        return EINVAL;
    }

    int master = -1;
    int slave = -1;
    if (openpty(&master, &slave, NULL, NULL, NULL) != 0) {
        return errno;
    }

    // Suppress PTY echo so interactive password writes are never echoed back.
    struct termios term;
    if (tcgetattr(slave, &term) == 0) {
        term.c_lflag &= ~(tcflag_t)ECHO;
        tcsetattr(slave, TCSANOW, &term);
    }

    pid_t pid = fork();
    if (pid < 0) {
        int saved_errno = errno;
        close(master);
        close(slave);
        return saved_errno;
    }

    if (pid == 0) {
        // Child process: strictly async-signal-safe POSIX calls only.
        close(master);

        if (setsid() < 0) {
            _exit(125);
        }

        if (ioctl(slave, TIOCSCTTY, 0) < 0) {
            _exit(125);
        }

        dup2(slave, STDIN_FILENO);
        if (redirect_stdout_null != 0) {
            int null_fd = open("/dev/null", O_WRONLY);
            if (null_fd >= 0) {
                dup2(null_fd, STDOUT_FILENO);
                if (null_fd > 2) {
                    close(null_fd);
                }
            } else {
                dup2(slave, STDOUT_FILENO);
            }
        } else {
            dup2(slave, STDOUT_FILENO);
        }
        dup2(slave, STDERR_FILENO);

        if (slave > 2) {
            close(slave);
        }

        if (working_dir != NULL && working_dir[0] != '\0') {
            if (chdir(working_dir) != 0) {
                _exit(126);
            }
        }

        execv(executable, argv);
        _exit(127);
    }

    // Parent process.
    close(slave);

    int flags = fcntl(master, F_GETFD);
    if (flags >= 0) {
        fcntl(master, F_SETFD, flags | FD_CLOEXEC);
    }
    int status_flags = fcntl(master, F_GETFL);
    if (status_flags >= 0) {
        fcntl(master, F_SETFL, status_flags | O_NONBLOCK);
    }

    *out_master_fd = master;
    *out_pid = pid;
    return 0;
}

void cpty_kill_group(pid_t pid, int sig) {
    if (pid > 0) {
        kill(-pid, sig);
    }
}

int cpty_wait_nonblocking(pid_t pid, int *out_exited, int *out_exit_code) {
    if (pid <= 0 || !out_exited || !out_exit_code) {
        return EINVAL;
    }

    int status = 0;
    pid_t result;
    do {
        result = waitpid(pid, &status, WNOHANG);
    } while (result < 0 && errno == EINTR);

    if (result == 0) {
        *out_exited = 0;
        *out_exit_code = 0;
        return 0;
    }

    if (result < 0) {
        return errno;
    }

    *out_exited = 1;
    if (WIFEXITED(status)) {
        *out_exit_code = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        *out_exit_code = 128 + WTERMSIG(status);
    } else {
        *out_exit_code = 1;
    }
    return 0;
}
