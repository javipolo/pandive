// BlueZ objects, adapter and discovery over D-Bus (see bluez.h).
#include "bluez.h"

#include <string.h>

static const char *KEYWORDS[] = {
    "peregrine", "perdix", "petrel", "teric", "nerd", "tern", // Shearwater
    "mares", "puck", "quad", "genius", "sirius",               // Mares
    "suunto", "eon", "d5",                                     // Suunto
    "shearwater", "garmin", "descent", "oceanic", "aqualung",
    "scubapro", "galileo", "ratio", "divesoft",
    "ostc", "hw ", "heinrichs", "mclean", "cressi", "deepblu", "cosmiq",
};

gboolean bluez_likely_dive_computer(const gchar *name) {
    g_autofree gchar *n = g_utf8_strdown(name, -1);
    for (gsize i = 0; i < G_N_ELEMENTS(KEYWORDS); i++)
        if (strstr(n, KEYWORDS[i])) return TRUE;
    return FALSE;
}

GVariant *bluez_managed_objects(GDBusConnection *bus) {
    g_autoptr(GVariant) res = g_dbus_connection_call_sync(bus, BLUEZ, "/",
        IFACE_OBJECTS, "GetManagedObjects", NULL,
        G_VARIANT_TYPE("(a{oa{sa{sv}}})"), G_DBUS_CALL_FLAGS_NONE, 5000, NULL, NULL);
    return res ? g_variant_get_child_value(res, 0) : NULL;
}

gchar *bluez_adapter_path(GDBusConnection *bus, gboolean *powered) {
    g_autoptr(GVariant) objs = bluez_managed_objects(bus);
    if (!objs) return NULL;
    GVariantIter it;
    const gchar *path;
    GVariant *ifaces;
    g_variant_iter_init(&it, objs);
    while (g_variant_iter_next(&it, "{&o@a{sa{sv}}}", &path, &ifaces)) {
        g_autoptr(GVariant) props =
            g_variant_lookup_value(ifaces, IFACE_ADAPTER, G_VARIANT_TYPE("a{sv}"));
        g_variant_unref(ifaces);
        if (!props) continue;
        if (powered) {
            gboolean p = FALSE;
            g_variant_lookup(props, "Powered", "b", &p);
            *powered = p;
        }
        return g_strdup(path);
    }
    return NULL;
}

void bluez_power_on(GDBusConnection *bus) {
    g_autofree gchar *ad = bluez_adapter_path(bus, NULL);
    if (!ad) return;
    g_autoptr(GVariant) r = g_dbus_connection_call_sync(bus, BLUEZ, ad, IFACE_PROPS,
        "Set", g_variant_new("(ssv)", IFACE_ADAPTER, "Powered", g_variant_new_boolean(TRUE)),
        NULL, G_DBUS_CALL_FLAGS_NONE, 5000, NULL, NULL);
}

gboolean bluez_start_discovery(GDBusConnection *bus, const gchar *adapter,
                               gboolean duplicates, GError **error) {
    GVariantBuilder b;
    g_variant_builder_init(&b, G_VARIANT_TYPE("a{sv}"));
    g_variant_builder_add(&b, "{sv}", "Transport", g_variant_new_string("le"));
    if (duplicates)
        g_variant_builder_add(&b, "{sv}", "DuplicateData", g_variant_new_boolean(TRUE));
    g_autoptr(GVariant) f = g_dbus_connection_call_sync(bus, BLUEZ, adapter, IFACE_ADAPTER,
        "SetDiscoveryFilter", g_variant_new("(a{sv})", &b), NULL,
        G_DBUS_CALL_FLAGS_NONE, 3000, NULL, NULL);
    g_autoptr(GVariant) r = g_dbus_connection_call_sync(bus, BLUEZ, adapter, IFACE_ADAPTER,
        "StartDiscovery", NULL, NULL, G_DBUS_CALL_FLAGS_NONE, 3000, NULL, error);
    return r != NULL;
}

void bluez_stop_discovery(GDBusConnection *bus, const gchar *adapter) {
    g_autoptr(GVariant) r = g_dbus_connection_call_sync(bus, BLUEZ, adapter, IFACE_ADAPTER,
        "StopDiscovery", NULL, NULL, G_DBUS_CALL_FLAGS_NONE, 3000, NULL, NULL);
}
