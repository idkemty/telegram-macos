"""portal.py light|dark <command> ...: stands for the settings portal of a desktop with this appearance and starts the command beside it."""
import subprocess
import sys
import threading

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

SPACE, SCHEME = "org.freedesktop.appearance", dbus.UInt32({"dark": 1, "light": 2}[sys.argv[1]], variant_level=1)


class Settings(dbus.service.Object):
    @dbus.service.method("org.freedesktop.portal.Settings", in_signature="as", out_signature="a{sa{sv}}")
    def ReadAll(self, _):
        return {SPACE: dbus.Dictionary({"color-scheme": SCHEME}, signature="sv")}

    @dbus.service.method("org.freedesktop.portal.Settings", in_signature="ss", out_signature="v")
    def Read(self, space, key):
        return SCHEME

    @dbus.service.method("org.freedesktop.portal.Settings", in_signature="ss", out_signature="v")
    def ReadOne(self, space, key):
        return SCHEME


DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.freedesktop.portal.Desktop", bus)
Settings(bus, "/org/freedesktop/portal/desktop")
loop = GLib.MainLoop()


def start():
    subprocess.run(sys.argv[2:])
    GLib.idle_add(loop.quit)


threading.Thread(target=start).start()
loop.run()
