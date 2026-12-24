// Gta4CarPhysics.asi: puts the "GTA 4 Car Physics" switch in the pause menu's VISE Plugins page.
// The work itself is done by scripts\gta4-car-physics.luau; the two talk through VISE's events:
//   gta4-car-physics:set    from here,       {"on":false}
//   gta4-car-physics:state  from the script, {"on":true}
// The declarations follow VISE's public plugin interface, sdk/include/vise.h (ABI 1.5 and later).
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <mutex>
#include <string>

struct Str { const char* data; size_t len; };
struct Handle { uint32_t id, generation; };
using Status = int; // 0 is ok
using SelectFn = int32_t (*)(void* user, Handle entry);
using TickFn = void (*)(void* user, double seconds);
using EventFn = void (*)(void* user, Str name, Str json);
using Unused = void*;

struct EntryDesc {
    uint32_t size, flags;
    Str label;
    SelectFn on_select;
    void* on_command;
    void* user;
};
static_assert(sizeof(EntryDesc) == 48, "VISE_PAUSE_ENTRY_DESC_V15_SIZE");

struct Host {
    uint32_t size;
    uint16_t abi_major, abi_minor;
    void* ctx;
    void (*log)(void*, int level, Str);
    Status (*register_tick)(void*, TickFn, void*, Handle*);
    Unused unregister_tick;
    Status (*query_capability)(void*, Str, int32_t*);
    Unused register_ui, unregister_ui, invoke_native, invoke_interface, resolve_native_name;
    Unused is_menu_open, target_image;
    Status (*subscribe_event)(void*, Str, EventFn, void*, Handle*);
    Unused unsubscribe_event;
    Status (*emit_event)(void*, Str, Str, uint32_t flags);
    Unused register_script, unregister_script, script_wait, register_hud, unregister_hud;
    Unused register_key, unregister_key;
    Status (*register_pause_entry)(void*, const EntryDesc*, Handle*);
    Status (*unregister_pause_entry)(void*, Handle);
    Unused set_pause_page_active;
    Status (*return_to_pause_entry)(void*, Handle);
};

struct Info {
    uint32_t size;
    uint16_t abi_major, abi_minor;
    Str name, version, author;
};

static const Host* host;
static std::mutex lock;

static bool on = true;
static Handle entry{};

static Str view(const char* s) { return { s, strlen(s) }; }
static Str view(const std::string& s) { return { s.data(), s.size() }; }

static void say(const std::string& words, int level = 2) {
    const std::string line = "gta4-car-physics plugin: " + words;
    host->log(host->ctx, level, view(line));
}

static int32_t selected(void*, Handle);

// A label cannot be changed, so the entry is taken out and put back. It lands in the same place.
static void show() {
    if (entry.id != 0) {
        host->unregister_pause_entry(host->ctx, entry);
        entry = {};
    }
    const std::string label = std::string("GTA 4 Car Physics: ") + (on ? "On" : "Off");
    const EntryDesc desc{ sizeof(EntryDesc), 0, view(label), &selected, nullptr, nullptr };
    const Status status = host->register_pause_entry(host->ctx, &desc, &entry);
    if (status != 0)
        say("the menu entry was not added, status " + std::to_string(status), 3);
}

static int32_t selected(void*, Handle) {
    std::lock_guard<std::mutex> guard(lock);
    on = !on;
    // the script hears of it at its next tick, which is when the pause menu closes
    host->emit_event(host->ctx, view("gta4-car-physics:set"), view(on ? "{\"on\":true}" : "{\"on\":false}"), 1 /* deferred */);
    show();
    if (entry.id != 0)
        host->return_to_pause_entry(host->ctx, entry);
    return 1;
}

static void stateCame(void*, Str, Str json) {
    std::lock_guard<std::mutex> guard(lock);
    const std::string text(json.data ? json.data : "", json.data ? json.len : 0);
    const size_t at = text.find("\"on\"");
    const size_t value = at == std::string::npos ? at : text.find_first_not_of(" :\t", at + 4);
    if (value == std::string::npos)
        return;
    const bool now = text.compare(value, 4, "true") == 0;
    if (now == on || (!now && text.compare(value, 5, "false") != 0))
        return;
    on = now;
    if (entry.id != 0) // else the first tick puts it in
        show();
}

// The entry goes in at the first tick, when the game's menu is there. A refused one is tried again.
static void tick(void*, double seconds) {
    static double wait = 0;
    static int tries = 0;
    wait -= seconds;
    if (entry.id != 0 || wait > 0 || tries >= 10)
        return;
    wait = 3;
    tries++;
    std::lock_guard<std::mutex> guard(lock);
    show();
    if (entry.id != 0)
        say("the switch is in the pause menu, under VISE Plugins");
}

extern "C" __declspec(dllexport) Status vise_plugin_init(const Host* h, Info* info) {
    if (!h || !info || h->abi_major != 1 || h->size < sizeof(Host))
        return 2; // abi mismatch
    host = h;
    info->size = sizeof(Info); // VISE hands this over blank
    info->abi_major = 1;
    info->abi_minor = 5;
    info->name = view("gta4-car-physics");
    info->version = view("1.1");
    info->author = view("gta4-car-physics");
    int32_t can = 0;
    if (host->query_capability(host->ctx, view("pause_menu"), &can) != 0 || !can) {
        say("this VISE has no pause menu entries", 3);
        return 3;
    }
    Handle events{}, ticks{};
    const Status heard = host->subscribe_event(host->ctx, view("gta4-car-physics:state"), &stateCame, nullptr, &events);
    const Status ticking = host->register_tick(host->ctx, &tick, nullptr, &ticks);
    say("ready, events " + std::to_string(heard) + ", ticks " + std::to_string(ticking));
    return ticking;
}
