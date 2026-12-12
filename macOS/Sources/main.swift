// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

signal(SIGPIPE, SIG_IGN)
let app = NSApplication.shared
let ide = IDE()
app.setActivationPolicy(.regular)
app.delegate = ide
app.run()
