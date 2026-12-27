"""portal.py light|dark <command> ...: stands for the settings portal of a desktop with this appearance and starts the command beside it.
When a file named flip appears in the folder, the appearance becomes the other one."""
import os
import subprocess
import sys
import threading

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

SPACE = "org.freedesktop.appearance"
number = {"dark": 1, "light": 2}[sys.argv[1]]


def scheme():
    return dbus.UInt32(number, variant_level=1)


class Settings(dbus.service.Object):
    @dbus.service.method("org.freedesktop.portal.Settings", in_signature="as", out_signature="a{sa{sv}}")
    def ReadAll(self, _):
        return {SPACE: dbus.Dictionary({"color-scheme": scheme()}, signature="sv")}

    @dbus.service.method("org.freedesktop.portal.Settings", in_signature="ss", out_signature="v")
    def Read(self, space, key):
        return scheme()

    @dbus.service.method("org.freedesktop.portal.Settings", in_signature="ss", out_signature="v")
    def ReadOne(self, space, key):
        return scheme()

    @dbus.service.signal("org.freedesktop.portal.Settings", signature="ssv")
    def SettingChanged(self, space, key, value):
        pass


def flip():
    global number
    if not os.path.exists("flip"):
        return True
    number = 3 - number
    settings.SettingChanged(SPACE, "color-scheme", scheme())
    return False


DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.freedesktop.portal.Desktop", bus)
settings = Settings(bus, "/org/freedesktop/portal/desktop")
loop = GLib.MainLoop()
GLib.timeout_add(200, flip)


def start():
    subprocess.run(sys.argv[2:])
    GLib.idle_add(loop.quit)


threading.Thread(target=start).start()
loop.run()
