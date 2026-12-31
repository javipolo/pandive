// BlueZ over D-Bus (GIO): object list, adapter and discovery, shared by the
// scan (dc_scanner.c) and the GATT connection (bluez_ble.c).
#ifndef PANDIVE_BLUEZ_H
#define PANDIVE_BLUEZ_H

#include <gio/gio.h>

G_BEGIN_DECLS

#define BLUEZ "org.bluez"
#define IFACE_ADAPTER "org.bluez.Adapter1"
#define IFACE_DEVICE "org.bluez.Device1"
#define IFACE_PROPS "org.freedesktop.DBus.Properties"
#define IFACE_OBJECTS "org.freedesktop.DBus.ObjectManager"

// Every BlueZ object as a{oa{sa{sv}}} (path -> interface -> properties), or
// NULL if BlueZ doesn't answer.
GVariant *bluez_managed_objects(GDBusConnection *bus);

// Path of the first adapter ("/org/bluez/hci0") or NULL. powered optional.
gchar *bluez_adapter_path(GDBusConnection *bus, gboolean *powered);

// Powers the adapter on (may fail due to rfkill/polkit; ignored).
void bluez_power_on(GDBusConnection *bus);

// Starts looking for BLE devices. duplicates: also report the ones already
// seen when they advertise again. FALSE + *error (optional) on failure.
gboolean bluez_start_discovery(GDBusConnection *bus, const gchar *adapter,
                               gboolean duplicates, GError **error);

void bluez_stop_discovery(GDBusConnection *bus, const gchar *adapter);

// Does the name look like a dive computer? (to highlight it in the scan)
gboolean bluez_likely_dive_computer(const gchar *name);

G_END_DECLS

#endif
