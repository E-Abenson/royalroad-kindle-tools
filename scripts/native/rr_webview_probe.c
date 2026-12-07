/*
 * Royal Road Kindle Tools — passive KPP WebView inventory.
 *
 * This module deliberately does NOT read a URL, title, cookie, DOM node or page
 * text. It only enumerates GTK widget types on the GTK main loop and checks
 * whether selected WebKit symbols are exported in the process.
 *
 * The only imported symbol is dlsym(), supplied by KPP's already-loaded
 * dynamic-loader runtime. Every GTK/WebKit function is resolved dynamically.
 */
typedef unsigned int rr_u32;
typedef unsigned long rr_gtype;

struct kppmod_context_v2 {
    rr_u32 abi;
    rr_u32 size;
    const char *id;
    const char *root;
    const char *process;
    const char *config;
    void *host_private;
};

struct kppmod_api_v2 {
    rr_u32 abi;
    rr_u32 size;
    void (*log)(const struct kppmod_context_v2 *, int, const char *);
    int (*claim_hook)(const struct kppmod_context_v2 *, const char *, const void *);
};

extern void *dlsym(void *handle, const char *symbol);
#define RR_RTLD_DEFAULT ((void *)0)
#define RR_LOG_INFO 6
#define RR_MAX_DEPTH 32u
#define RR_MAX_WIDGETS 2048u
#define RR_MAX_POLLS 120u
#define RR_POLL_INTERVAL_MS 1500u

struct rr_glist {
    void *data;
    struct rr_glist *next;
    struct rr_glist *prev;
};

typedef unsigned int (*rr_idle_add_fn)(int (*)(void *), void *);
typedef unsigned int (*rr_timeout_add_fn)(unsigned int, int (*)(void *), void *);
typedef struct rr_glist *(*rr_window_list_fn)(void);
typedef struct rr_glist *(*rr_children_fn)(void *);
typedef void (*rr_list_free_fn)(struct rr_glist *);
typedef rr_gtype (*rr_type_get_fn)(void);
typedef int (*rr_is_a_fn)(void *, rr_gtype);
typedef const char *(*rr_type_name_fn)(void *);

static const struct kppmod_api_v2 *rr_api;
static const struct kppmod_context_v2 *rr_context;

static rr_timeout_add_fn rr_timeout_add;
static rr_window_list_fn rr_window_list;
static rr_children_fn rr_children;
static rr_list_free_fn rr_list_free;
static rr_type_get_fn rr_container_type_get;
static rr_type_get_fn rr_webview_type_get;
static rr_is_a_fn rr_is_a;
static rr_type_name_fn rr_type_name;

static rr_gtype rr_container_type;
static rr_gtype rr_webview_type;
static unsigned int rr_poll_count;
static unsigned int rr_window_count;
static unsigned int rr_widget_count;
static unsigned int rr_webview_count;
static unsigned int rr_truncated;
static const char *rr_view_types[4];
static unsigned int rr_view_type_count;

static void rr_text(char *out, unsigned int *used, unsigned int capacity,
                    const char *value) {
    unsigned int i = 0;
    if (!value) return;
    while (value[i] && *used + 1u < capacity) {
        out[*used] = value[i];
        ++(*used);
        ++i;
    }
    out[*used] = '\0';
}

static void rr_number(char *out, unsigned int *used, unsigned int capacity,
                      unsigned long value) {
    static const unsigned long places[] = {
        1000000000ul, 100000000ul, 10000000ul, 1000000ul, 100000ul,
        10000ul, 1000ul, 100ul, 10ul, 1ul
    };
    unsigned int i;
    int started = 0;
    for (i = 0; i < 10u && *used + 1u < capacity; ++i) {
        unsigned int digit = 0;
        while (value >= places[i]) {
            value -= places[i];
            ++digit;
        }
        if (digit || started || places[i] == 1ul) {
            out[*used] = (char)('0' + digit);
            ++(*used);
            out[*used] = '\0';
            started = 1;
        }
    }
}

static int rr_equal(const char *left, const char *right) {
    unsigned int i = 0;
    if (!left || !right) return 0;
    while (left[i] && right[i] && left[i] == right[i]) ++i;
    return left[i] == '\0' && right[i] == '\0';
}

static char rr_lower(char value) {
    if (value >= 'A' && value <= 'Z') return (char)(value + ('a' - 'A'));
    return value;
}

static int rr_contains_ci(const char *text, const char *needle) {
    unsigned int i, j;
    if (!text || !needle || !needle[0]) return 0;
    for (i = 0; text[i]; ++i) {
        for (j = 0; needle[j]; ++j) {
            if (!text[i + j] ||
                rr_lower(text[i + j]) != rr_lower(needle[j])) break;
        }
        if (!needle[j]) return 1;
    }
    return 0;
}

static void rr_add_type(const char *name) {
    unsigned int i;
    if (!name || !name[0]) return;
    for (i = 0; i < rr_view_type_count; ++i) {
        if (rr_equal(rr_view_types[i], name)) return;
    }
    if (rr_view_type_count < 4u) {
        rr_view_types[rr_view_type_count++] = name;
    }
}

static void rr_log_symbols_and_scan(const char *result) {
    char message[1024];
    unsigned int used = 0;
    unsigned int i;
    message[0] = '\0';

    rr_text(message, &used, sizeof(message), "RRWVPROBE v1 result=");
    rr_text(message, &used, sizeof(message), result);
    rr_text(message, &used, sizeof(message), " process=kppmainapp windows=");
    rr_number(message, &used, sizeof(message), rr_window_count);
    rr_text(message, &used, sizeof(message), " widgets=");
    rr_number(message, &used, sizeof(message), rr_widget_count);
    rr_text(message, &used, sizeof(message), " webkit_views=");
    rr_number(message, &used, sizeof(message), rr_webview_count);
    rr_text(message, &used, sizeof(message), " truncated=");
    rr_text(message, &used, sizeof(message), rr_truncated ? "yes" : "no");
    rr_text(message, &used, sizeof(message), " webkit_type=");
    rr_text(message, &used, sizeof(message), rr_webview_type ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " execute_script_int=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_web_view_execute_script_return_int")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " execute_script_str=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_web_view_execute_script_return_str")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " execute_script_string=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_web_view_execute_script_return_string")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " get_uri=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_web_view_get_uri")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " get_dom_document=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_web_view_get_dom_document")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " dom_document_get_body=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_dom_document_get_body")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " dom_node_get_text_content=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_dom_node_get_text_content")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " dom_element_get_inner_text=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_dom_element_get_inner_text")
                ? "present" : "missing");

    if (rr_view_type_count) {
        rr_text(message, &used, sizeof(message), " view_types=");
        for (i = 0; i < rr_view_type_count; ++i) {
            if (i) rr_text(message, &used, sizeof(message), ",");
            rr_text(message, &used, sizeof(message), rr_view_types[i]);
        }
    }
    rr_api->log(rr_context, RR_LOG_INFO, message);
}

static void rr_scan_widget(void *widget, unsigned int depth) {
    const char *name = (const char *)0;
    int is_webview = 0;
    struct rr_glist *children;
    struct rr_glist *item;

    if (!widget) return;
    if (depth > RR_MAX_DEPTH || rr_widget_count >= RR_MAX_WIDGETS) {
        rr_truncated = 1u;
        return;
    }
    ++rr_widget_count;

    if (rr_type_name) name = rr_type_name(widget);
    if (rr_webview_type && rr_is_a) {
        is_webview = rr_is_a(widget, rr_webview_type);
    }
    if (!is_webview && name) {
        is_webview = rr_contains_ci(name, "webkit") ||
                     rr_contains_ci(name, "webview");
    }
    if (is_webview) {
        ++rr_webview_count;
        rr_add_type(name);
    }

    if (!rr_container_type || !rr_is_a || !rr_children || !rr_list_free ||
        !rr_is_a(widget, rr_container_type)) return;

    children = rr_children(widget);
    for (item = children; item; item = item->next) {
        if (rr_widget_count >= RR_MAX_WIDGETS) {
            rr_truncated = 1u;
            break;
        }
        rr_scan_widget(item->data, depth + 1u);
    }
    if (children) rr_list_free(children);
}

static void rr_resolve_scan_apis(void) {
    rr_window_list = (rr_window_list_fn)dlsym(RR_RTLD_DEFAULT,
                                               "gtk_window_list_toplevels");
    rr_children = (rr_children_fn)dlsym(RR_RTLD_DEFAULT,
                                         "gtk_container_get_children");
    rr_list_free = (rr_list_free_fn)dlsym(RR_RTLD_DEFAULT, "g_list_free");
    rr_container_type_get = (rr_type_get_fn)dlsym(RR_RTLD_DEFAULT,
                                                   "gtk_container_get_type");
    rr_webview_type_get = (rr_type_get_fn)dlsym(RR_RTLD_DEFAULT,
                                                 "webkit_web_view_get_type");
    rr_is_a = (rr_is_a_fn)dlsym(RR_RTLD_DEFAULT, "g_type_check_instance_is_a");
    rr_type_name = (rr_type_name_fn)dlsym(RR_RTLD_DEFAULT,
                                           "g_type_name_from_instance");
    if (rr_container_type_get) rr_container_type = rr_container_type_get();
    if (rr_webview_type_get) rr_webview_type = rr_webview_type_get();
}

static int rr_probe_tick(void *unused) {
    struct rr_glist *windows;
    struct rr_glist *item;
    (void)unused;

    ++rr_poll_count;
    rr_window_count = 0;
    rr_widget_count = 0;
    rr_webview_count = 0;
    rr_truncated = 0;
    rr_view_type_count = 0;

    windows = rr_window_list ? rr_window_list() : (struct rr_glist *)0;
    for (item = windows; item; item = item->next) {
        ++rr_window_count;
        rr_scan_widget(item->data, 0u);
        if (rr_widget_count >= RR_MAX_WIDGETS) {
            rr_truncated = 1u;
            break;
        }
    }
    if (windows && rr_list_free) rr_list_free(windows);

    if (rr_webview_count) {
        rr_log_symbols_and_scan("found");
        return 0;
    }
    if (rr_poll_count >= RR_MAX_POLLS) {
        rr_log_symbols_and_scan("not-found");
        return 0;
    }
    return 1;
}

static int rr_start_probe(void *unused) {
    (void)unused;
    rr_resolve_scan_apis();
    if (!rr_window_list || !rr_children || !rr_list_free ||
        !rr_container_type || !rr_is_a || !rr_type_name) {
        rr_log_symbols_and_scan("gtk-api-unavailable");
        return 0;
    }
    if (!rr_timeout_add) {
        rr_log_symbols_and_scan("glib-timeout-unavailable");
        return 0;
    }
    rr_timeout_add(RR_POLL_INTERVAL_MS, rr_probe_tick, (void *)0);
    return 0;
}

__attribute__((visibility("default")))
int kppmod_init_v2(const struct kppmod_api_v2 *api,
                   const struct kppmod_context_v2 *context) {
    rr_idle_add_fn idle_add;
    if (!api || !context || api->abi != 2u || context->abi != 2u ||
        api->size < sizeof(*api) || context->size < sizeof(*context) ||
        !api->log) {
        return 22;
    }

    rr_api = api;
    rr_context = context;

    if (!context->process || !rr_equal(context->process, "kppmainapp")) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v1 skipped: unexpected process context");
        return 0;
    }

    idle_add = (rr_idle_add_fn)dlsym(RR_RTLD_DEFAULT, "g_idle_add");
    rr_timeout_add = (rr_timeout_add_fn)dlsym(RR_RTLD_DEFAULT, "g_timeout_add");
    if (!idle_add) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v1 result=glib-idle-unavailable");
        return 0;
    }

    rr_api->log(rr_context, RR_LOG_INFO,
                "RRWVPROBE v1 initialised; passive GTK/WebKit inventory scheduled");
    idle_add(rr_start_probe, (void *)0);
    return 0;
}
