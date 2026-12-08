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
typedef void (*rr_container_callback_fn)(void *, void *);
typedef void (*rr_container_forall_fn)(void *, rr_container_callback_fn, void *);
typedef rr_gtype (*rr_type_get_fn)(void);
typedef const char *(*rr_gtype_name_fn)(rr_gtype);
typedef int (*rr_is_a_fn)(void *, rr_gtype);
typedef const char *(*rr_type_name_fn)(void *);

static const struct kppmod_api_v2 *rr_api;
static const struct kppmod_context_v2 *rr_context;

static rr_timeout_add_fn rr_timeout_add;
static rr_window_list_fn rr_window_list;
static rr_children_fn rr_children;
static rr_container_forall_fn rr_container_forall;
static rr_list_free_fn rr_list_free;
static rr_type_get_fn rr_container_type_get;
static rr_type_get_fn rr_webview_type_get;
static rr_gtype_name_fn rr_gtype_name;
static rr_is_a_fn rr_is_a;
static rr_type_name_fn rr_type_name;

static rr_gtype rr_container_type;
static rr_gtype rr_webview_type;
static unsigned int rr_poll_count;
static unsigned int rr_window_count;
static unsigned int rr_widget_count;
static unsigned int rr_webview_count;
static unsigned int rr_truncated;
static unsigned int rr_used_container_forall;
#define RR_MAX_TYPE_SAMPLES 18u
#define RR_MAX_CANDIDATE_TYPES 12u
static const char *rr_type_samples[RR_MAX_TYPE_SAMPLES];
static unsigned int rr_type_sample_counts[RR_MAX_TYPE_SAMPLES];
static unsigned int rr_type_sample_count;
static unsigned int rr_type_sample_overflow;
static const char *rr_candidate_types[RR_MAX_CANDIDATE_TYPES];
static unsigned int rr_candidate_type_counts[RR_MAX_CANDIDATE_TYPES];
static unsigned int rr_candidate_type_count;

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

static void rr_record_type_name(const char *name, const char **names,
                                 unsigned int *counts, unsigned int *used,
                                 unsigned int capacity, unsigned int *overflow) {
    unsigned int i;
    if (!name || !name[0]) return;
    for (i = 0; i < *used; ++i) {
        if (rr_equal(names[i], name)) {
            ++counts[i];
            return;
        }
    }
    if (*used < capacity) {
        names[*used] = name;
        counts[*used] = 1u;
        ++(*used);
    } else if (overflow) {
        ++(*overflow);
    }
}

static int rr_is_candidate_type(const char *name) {
    return rr_contains_ci(name, "webkit") ||
           rr_contains_ci(name, "webview") ||
           rr_contains_ci(name, "browser") ||
           rr_contains_ci(name, "react") ||
           rr_contains_ci(name, "slate") ||
           rr_contains_ci(name, "chrome") ||
           rr_contains_ci(name, "page") ||
           rr_contains_ci(name, "scroll") ||
           rr_contains_ci(name, "render") ||
           rr_contains_ci(name, "html") ||
           rr_contains_ci(name, "surface") ||
           rr_contains_ci(name, "content");
}

static void rr_record_widget_type(const char *name) {
    rr_record_type_name(name, rr_type_samples, rr_type_sample_counts,
                        &rr_type_sample_count, RR_MAX_TYPE_SAMPLES,
                        &rr_type_sample_overflow);
    if (rr_is_candidate_type(name)) {
        unsigned int unused_overflow = 0u;
        rr_record_type_name(name, rr_candidate_types, rr_candidate_type_counts,
                            &rr_candidate_type_count, RR_MAX_CANDIDATE_TYPES,
                            &unused_overflow);
    }
}

static void rr_append_type_list(char *message, unsigned int *used,
                                unsigned int capacity, const char **names,
                                const unsigned int *counts,
                                unsigned int count) {
    unsigned int i;
    for (i = 0; i < count; ++i) {
        if (i) rr_text(message, used, capacity, ",");
        rr_text(message, used, capacity, names[i]);
        rr_text(message, used, capacity, ":");
        rr_number(message, used, capacity, counts[i]);
    }
}

static void rr_log_symbols_and_scan(const char *result) {
    char message[2048];
    unsigned int used = 0;
    message[0] = '\0';

    rr_text(message, &used, sizeof(message), "RRWVPROBE v2 result=");
    rr_text(message, &used, sizeof(message), result);
    rr_text(message, &used, sizeof(message), " process=kppmainapp windows=");
    rr_number(message, &used, sizeof(message), rr_window_count);
    rr_text(message, &used, sizeof(message), " widgets=");
    rr_number(message, &used, sizeof(message), rr_widget_count);
    rr_text(message, &used, sizeof(message), " webkit_views=");
    rr_number(message, &used, sizeof(message), rr_webview_count);
    rr_text(message, &used, sizeof(message), " polls=");
    rr_number(message, &used, sizeof(message), rr_poll_count);
    rr_text(message, &used, sizeof(message), " truncated=");
    rr_text(message, &used, sizeof(message), rr_truncated ? "yes" : "no");
    rr_text(message, &used, sizeof(message), " child_traversal=");
    rr_text(message, &used, sizeof(message),
            rr_used_container_forall ? "forall" : "get_children");
    rr_text(message, &used, sizeof(message), " gtk_container_forall=");
    rr_text(message, &used, sizeof(message),
            rr_container_forall ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " webkit_type=");
    rr_text(message, &used, sizeof(message), rr_webview_type ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " webkit_gtype_id=");
    rr_number(message, &used, sizeof(message), rr_webview_type);
    rr_text(message, &used, sizeof(message), " webkit_gtype_name=");
    rr_text(message, &used, sizeof(message),
            (rr_webview_type && rr_gtype_name)
                ? rr_gtype_name(rr_webview_type) : "unavailable");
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

    rr_text(message, &used, sizeof(message), " type_samples=");
    if (rr_type_sample_count) {
        rr_append_type_list(message, &used, sizeof(message), rr_type_samples,
                            rr_type_sample_counts, rr_type_sample_count);
    } else {
        rr_text(message, &used, sizeof(message), "none");
    }
    rr_text(message, &used, sizeof(message), " type_sample_overflow=");
    rr_number(message, &used, sizeof(message), rr_type_sample_overflow);

    rr_text(message, &used, sizeof(message), " candidate_types=");
    if (rr_candidate_type_count) {
        rr_append_type_list(message, &used, sizeof(message), rr_candidate_types,
                            rr_candidate_type_counts, rr_candidate_type_count);
    } else {
        rr_text(message, &used, sizeof(message), "none");
    }
    rr_api->log(rr_context, RR_LOG_INFO, message);
}

static void rr_scan_widget(void *widget, unsigned int depth);

static void rr_scan_child(void *child, void *depth_pointer) {
    unsigned int child_depth = depth_pointer
        ? *(const unsigned int *)depth_pointer : 0u;
    rr_scan_widget(child, child_depth);
}

static void rr_scan_widget(void *widget, unsigned int depth) {
    const char *name = (const char *)0;
    int is_webview = 0;
    unsigned int child_depth;
    struct rr_glist *children;
    struct rr_glist *item;

    if (!widget) return;
    if (depth > RR_MAX_DEPTH || rr_widget_count >= RR_MAX_WIDGETS) {
        rr_truncated = 1u;
        return;
    }
    ++rr_widget_count;

    if (rr_type_name) name = rr_type_name(widget);
    rr_record_widget_type(name);

    if (rr_webview_type && rr_is_a) {
        is_webview = rr_is_a(widget, rr_webview_type);
    }
    if (!is_webview && name) {
        is_webview = rr_contains_ci(name, "webkit") ||
                     rr_contains_ci(name, "webview");
    }
    if (is_webview) {
        ++rr_webview_count;
        if (!rr_is_candidate_type(name)) {
            rr_record_type_name(name, rr_candidate_types, rr_candidate_type_counts,
                                &rr_candidate_type_count, RR_MAX_CANDIDATE_TYPES,
                                (unsigned int *)0);
        }
    }

    if (!rr_container_type || !rr_is_a ||
        !rr_is_a(widget, rr_container_type)) return;

    child_depth = depth + 1u;
    if (rr_container_forall) {
        rr_container_forall(widget, rr_scan_child, &child_depth);
        return;
    }

    if (!rr_children || !rr_list_free) return;
    children = rr_children(widget);
    for (item = children; item; item = item->next) {
        if (rr_widget_count >= RR_MAX_WIDGETS) {
            rr_truncated = 1u;
            break;
        }
        rr_scan_widget(item->data, child_depth);
    }
    if (children) rr_list_free(children);
}

static void rr_resolve_scan_apis(void) {
    rr_window_list = (rr_window_list_fn)dlsym(RR_RTLD_DEFAULT,
                                               "gtk_window_list_toplevels");
    rr_children = (rr_children_fn)dlsym(RR_RTLD_DEFAULT,
                                         "gtk_container_get_children");
    rr_container_forall = (rr_container_forall_fn)dlsym(
        RR_RTLD_DEFAULT, "gtk_container_forall");
    rr_list_free = (rr_list_free_fn)dlsym(RR_RTLD_DEFAULT, "g_list_free");
    rr_container_type_get = (rr_type_get_fn)dlsym(RR_RTLD_DEFAULT,
                                                   "gtk_container_get_type");
    rr_webview_type_get = (rr_type_get_fn)dlsym(RR_RTLD_DEFAULT,
                                                 "webkit_web_view_get_type");
    rr_gtype_name = (rr_gtype_name_fn)dlsym(RR_RTLD_DEFAULT, "g_type_name");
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
    rr_type_sample_count = 0u;
    rr_type_sample_overflow = 0u;
    rr_candidate_type_count = 0u;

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
    rr_used_container_forall = rr_container_forall ? 1u : 0u;
    if (!rr_window_list || (!rr_container_forall && !rr_children) ||
        !rr_list_free || !rr_container_type || !rr_is_a || !rr_type_name) {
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
                    "RRWVPROBE v2 skipped: unexpected process context");
        return 0;
    }

    idle_add = (rr_idle_add_fn)dlsym(RR_RTLD_DEFAULT, "g_idle_add");
    rr_timeout_add = (rr_timeout_add_fn)dlsym(RR_RTLD_DEFAULT, "g_timeout_add");
    rr_used_container_forall = 0u;
    if (!idle_add) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v2 result=glib-idle-unavailable");
        return 0;
    }

    rr_api->log(rr_context, RR_LOG_INFO,
                "RRWVPROBE v2 initialised; passive GTK/WebKit inventory scheduled");
    idle_add(rr_start_probe, (void *)0);
    return 0;
}
