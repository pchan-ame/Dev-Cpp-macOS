// SPDX-License-Identifier: GPL-2.0-or-later
#include <curses.h>
#include <stdio.h>

int main(void) {
    puts("primary-before");
    fflush(stdout);
    if (!initscr()) return 1;
    cbreak();
    noecho();
    keypad(stdscr, TRUE);
    curs_set(0);
    timeout(8000);
    mvaddstr(0, 0, "TUI ready");
    refresh();
    int key = getch();
    endwin();
    if (key != KEY_UP) {
        fprintf(stderr, "Expected KEY_UP, got %d\n", key);
        return 2;
    }
    puts("primary-after");
    return 0;
}
