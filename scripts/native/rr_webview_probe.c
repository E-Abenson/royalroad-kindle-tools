/*
 * Royal Road Kindle Tools — bounded, read-only Royal Road WebReader probe.
 *
 * This module runs in KPPMainApp and WebReader. It records bounded full URIs
 * for discovered WebKit views (including paths and query strings), then checks
 * the host internally to select a visible royalroad.com view. It first looks for
 * Royal Road's chapter-content element, falls back to body text, and records no
 * more than 768 UTF-8 bytes. It never accesses cookies, executes JavaScript,
 * or modifies the DOM. URI logging can include sensitive query parameters.
 *
 * The only imported symbol is dlsym(), supplied by KPP's already-loaded
 * dynamic-loader runtime. GTK/WebKit/GLib functions are resolved dynamically.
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

#define RR_PROBE_INTERVAL_MS 2500u
#define RR_WAIT_NOTICE_INTERVAL_PASSES 24u
#define RR_WAIT_REPEAT_INTERVAL_PASSES 24u
#define RR_FOLLOWUP_UPLOAD_PASSES 48u
#define RR_MAX_FOLLOWUP_UPLOAD_ATTEMPTS 3u
#define RR_URL_UPLOAD_RETRY_PASSES 24u
#define RR_MAX_URL_UPLOAD_ATTEMPTS 3u
#define RR_TEXT_SAMPLE_MAX 768u
#define RR_URI_LOG_MAX 4096u
#define RR_MAX_TRACKED_WEBVIEWS 8u
#define RR_MIN_BODY_BYTES 96u

struct rr_glist {
    void *data;
    struct rr_glist *next;
    struct rr_glist *prev;
};

typedef unsigned int (*rr_idle_add_fn)(int (*)(void *), void *);
typedef struct rr_glist *(*rr_window_list_fn)(void);
typedef struct rr_glist *(*rr_children_fn)(void *);
typedef void (*rr_list_free_fn)(struct rr_glist *);
typedef void (*rr_container_callback_fn)(void *, void *);
typedef void (*rr_container_forall_fn)(void *, rr_container_callback_fn, void *);
typedef rr_gtype (*rr_type_get_fn)(void);
typedef const char *(*rr_gtype_name_fn)(rr_gtype);
typedef int (*rr_is_a_fn)(void *, rr_gtype);
typedef const char *(*rr_type_name_fn)(void *);

struct rr_allocation { int x; int y; int width; int height; };
struct rr_webview_uri_seen {
    void *widget;
    unsigned long uri_hash;
    unsigned int seen_this_pass;
};
typedef int (*rr_widget_flag_fn)(void *);
typedef void (*rr_widget_allocation_fn)(void *, struct rr_allocation *);
typedef const char *(*rr_webview_uri_fn)(void *);
typedef void *(*rr_webview_document_fn)(void *);
typedef void *(*rr_document_body_fn)(void *);
typedef char *(*rr_dom_text_content_fn)(void *);
typedef void *(*rr_document_elements_by_class_fn)(void *, const char *);
typedef unsigned long (*rr_collection_length_fn)(void *);
typedef void *(*rr_collection_item_fn)(void *, unsigned long);
typedef void (*rr_object_unref_fn)(void *);
typedef void (*rr_free_fn)(void *);
typedef unsigned int (*rr_timeout_add_fn)(unsigned int, int (*)(void *), void *);
typedef int (*rr_spawn_command_line_async_fn)(const char *, void **);

#define RR_AUTO_DIAGNOSTIC_COMMAND "/bin/sh /mnt/us/documents/KPP-WebKit-Process-Check.sh --auto"

static rr_spawn_command_line_async_fn rr_spawn_command_line_async;
static unsigned int rr_wait_upload_started;
static unsigned int rr_success_upload_started;
static unsigned int rr_followup_upload_started;
static unsigned int rr_followup_upload_attempts;
static unsigned int rr_royalroad_url_seen;
static unsigned int rr_url_upload_started;
static unsigned int rr_url_upload_attempts;
static unsigned int rr_url_upload_last_attempt_pass;

static const struct kppmod_api_v2 *rr_api;
static const struct kppmod_context_v2 *rr_context;

static rr_window_list_fn rr_window_list;
static rr_children_fn rr_children;
static rr_container_forall_fn rr_container_forall;
static rr_list_free_fn rr_list_free;
static rr_type_get_fn rr_container_type_get;
static rr_type_get_fn rr_webview_type_get;
static rr_gtype_name_fn rr_gtype_name;
static rr_is_a_fn rr_is_a;
static rr_type_name_fn rr_type_name;

static rr_widget_flag_fn rr_widget_get_visible;
static rr_widget_flag_fn rr_widget_get_mapped;
static rr_widget_allocation_fn rr_widget_get_allocation;
static rr_webview_uri_fn rr_webview_get_uri;
static rr_webview_document_fn rr_webview_get_document;
static rr_document_body_fn rr_document_get_body;
static rr_dom_text_content_fn rr_dom_node_get_text;
static rr_document_elements_by_class_fn rr_document_get_elements_by_class;
static rr_collection_length_fn rr_collection_get_length;
static rr_collection_item_fn rr_collection_get_item;
static rr_object_unref_fn rr_object_unref;
static rr_free_fn rr_g_free;
static rr_timeout_add_fn rr_timeout_add;

static void *rr_selected_webview;
static unsigned int rr_visible_royalroad_views;
static unsigned long rr_selected_area;
static unsigned int rr_probe_passes;

static rr_gtype rr_container_type;
static rr_gtype rr_webview_type;
static unsigned int rr_window_count;
static unsigned int rr_widget_count;
static unsigned int rr_webview_count;
static unsigned int rr_webview_visible_count;
static unsigned int rr_webview_mapped_count;
static unsigned int rr_webview_visible_mapped_count;
static unsigned int rr_webview_uri_set_count;
static unsigned int rr_webview_royalroad_host_count;
static unsigned int rr_webview_zero_area_count;
static unsigned int rr_truncated;
static struct rr_webview_uri_seen rr_uri_seen[RR_MAX_TRACKED_WEBVIEWS];
static unsigned int rr_uri_seen_count;
static unsigned int rr_uri_seen_overflow;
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

static int rr_is_kppmainapp_process_name(const char *process) {
    return rr_equal(process, "kppmainapp") || rr_equal(process, "KPPMainApp");
}

static int rr_is_supported_process_name(const char *process) {
    return rr_is_kppmainapp_process_name(process) || rr_equal(process, "webreader");
}

static int rr_is_wait_upload_owner_for_process(const char *process) {
    return rr_is_kppmainapp_process_name(process);
}

static int rr_is_wait_upload_owner(void) {
    return rr_context && rr_is_wait_upload_owner_for_process(rr_context->process);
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

    rr_text(message, &used, sizeof(message), "RRWVPROBE v10 result=");
    rr_text(message, &used, sizeof(message), result);
    rr_text(message, &used, sizeof(message), " process=");
    rr_text(message, &used, sizeof(message),
            rr_context && rr_context->process ? rr_context->process : "unknown");
    rr_text(message, &used, sizeof(message), " windows=");
    rr_number(message, &used, sizeof(message), rr_window_count);
    rr_text(message, &used, sizeof(message), " widgets=");
    rr_number(message, &used, sizeof(message), rr_widget_count);
    rr_text(message, &used, sizeof(message), " webkit_views=");
    rr_number(message, &used, sizeof(message), rr_webview_count);
    rr_text(message, &used, sizeof(message), " webkit_visible=");
    rr_number(message, &used, sizeof(message), rr_webview_visible_count);
    rr_text(message, &used, sizeof(message), " webkit_mapped=");
    rr_number(message, &used, sizeof(message), rr_webview_mapped_count);
    rr_text(message, &used, sizeof(message), " webkit_visible_mapped=");
    rr_number(message, &used, sizeof(message), rr_webview_visible_mapped_count);
    rr_text(message, &used, sizeof(message), " webkit_uri_set=");
    rr_number(message, &used, sizeof(message), rr_webview_uri_set_count);
    rr_text(message, &used, sizeof(message), " webkit_royalroad_host=");
    rr_number(message, &used, sizeof(message), rr_webview_royalroad_host_count);
    rr_text(message, &used, sizeof(message), " webkit_zero_area=");
    rr_number(message, &used, sizeof(message), rr_webview_zero_area_count);
    rr_text(message, &used, sizeof(message), " visible_rr_views=");
    rr_number(message, &used, sizeof(message), rr_visible_royalroad_views);
    rr_text(message, &used, sizeof(message), " passes=");
    rr_number(message, &used, sizeof(message), rr_probe_passes);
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
    rr_text(message, &used, sizeof(message), " dom_document_get_elements_by_class_name=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_dom_document_get_elements_by_class_name")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " dom_collection_get_length=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_dom_html_collection_get_length")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " dom_collection_item=");
    rr_text(message, &used, sizeof(message),
            dlsym(RR_RTLD_DEFAULT, "webkit_dom_html_collection_item")
                ? "present" : "missing");
    rr_text(message, &used, sizeof(message), " execute_script_return_str_call=");
    rr_text(message, &used, sizeof(message), "not-called-unknown-abi");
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


static int rr_starts_with_ci(const char *value, const char *prefix) {
    unsigned int i = 0;
    if (!value || !prefix) return 0;
    while (prefix[i]) {
        if (!value[i] || rr_lower(value[i]) != rr_lower(prefix[i])) return 0;
        ++i;
    }
    return 1;
}

/* Match the Royal Road host internally; the bounded URI is logged separately. */
static int rr_is_royalroad_uri(const char *uri) {
    const char *host;
    unsigned int i;
    if (rr_starts_with_ci(uri, "https://")) host = uri + 8;
    else if (rr_starts_with_ci(uri, "http://")) host = uri + 7;
    else return 0;
    if (rr_starts_with_ci(host, "www.")) host += 4;
    for (i = 0; i < 13u; ++i) {
        static const char expected[] = "royalroad.com";
        if (!host[i] || rr_lower(host[i]) != expected[i]) return 0;
    }
    return host[13] == '\0' || host[13] == '/' ||
           host[13] == '?' || host[13] == '#' || host[13] == ':';
}

static unsigned long rr_hash_bounded_uri(const char *uri) {
    unsigned long hash = 2166136261ul;
    unsigned int i = 0u;
    if (!uri) return 0ul;
    while (uri[i] && i < RR_URI_LOG_MAX) {
        hash ^= (unsigned char)uri[i];
        hash *= 16777619ul;
        ++i;
    }
    hash ^= i;
    return hash;
}

/* Return true only for a new WebView or a changed URI, avoiding repeated logs. */
static void rr_reset_uri_seen_flags(void) {
    unsigned int i;
    for (i = 0u; i < rr_uri_seen_count; ++i)
        rr_uri_seen[i].seen_this_pass = 0u;
}

static void rr_prune_unseen_uri_webviews(void) {
    unsigned int read_index, write_index = 0u;
    for (read_index = 0u; read_index < rr_uri_seen_count; ++read_index) {
        if (!rr_uri_seen[read_index].seen_this_pass) continue;
        if (write_index != read_index)
            rr_uri_seen[write_index] = rr_uri_seen[read_index];
        ++write_index;
    }
    rr_uri_seen_count = write_index;
}

static int rr_uri_changed_for_webview(void *widget, const char *uri) {
    unsigned int i;
    unsigned long hash;
    int has_uri = uri && uri[0];
    if (!widget) return 0;
    hash = has_uri ? rr_hash_bounded_uri(uri) : 0ul;
    for (i = 0u; i < rr_uri_seen_count; ++i) {
        if (rr_uri_seen[i].widget != widget) continue;
        rr_uri_seen[i].seen_this_pass = 1u;
        if (rr_uri_seen[i].uri_hash == hash) return 0;
        rr_uri_seen[i].uri_hash = hash;
        return has_uri;
    }
    if (rr_uri_seen_count >= RR_MAX_TRACKED_WEBVIEWS) {
        ++rr_uri_seen_overflow;
        return 0;
    }
    rr_uri_seen[rr_uri_seen_count].widget = widget;
    rr_uri_seen[rr_uri_seen_count].uri_hash = hash;
    rr_uri_seen[rr_uri_seen_count].seen_this_pass = 1u;
    ++rr_uri_seen_count;
    return has_uri;
}

static void rr_log_webview_uri(const char *source, unsigned int index,
        unsigned int visible, unsigned int mapped, unsigned int royalroad_host,
        int width, int height);

static void rr_consider_webview(void *widget) {
    struct rr_allocation allocation;
    const char *uri;
    unsigned long area = 0ul;
    unsigned int visible, mapped, royalroad;
    if (!widget || !rr_context ||
        !rr_is_supported_process_name(rr_context->process)) return;
    if (!rr_widget_get_visible || !rr_widget_get_mapped ||
        !rr_widget_get_allocation || !rr_webview_get_uri) return;

    visible = rr_widget_get_visible(widget) ? 1u : 0u;
    mapped = rr_widget_get_mapped(widget) ? 1u : 0u;
    if (visible) ++rr_webview_visible_count;
    if (mapped) ++rr_webview_mapped_count;
    if (visible && mapped) ++rr_webview_visible_mapped_count;

    uri = rr_webview_get_uri(widget);
    if (uri && uri[0]) ++rr_webview_uri_set_count;
    royalroad = rr_is_royalroad_uri(uri) ? 1u : 0u;
    if (royalroad) ++rr_webview_royalroad_host_count;

    allocation.x = allocation.y = allocation.width = allocation.height = 0;
    rr_widget_get_allocation(widget, &allocation);
    if (allocation.width > 0 && allocation.height > 0) {
        area = (unsigned long)allocation.width * (unsigned long)allocation.height;
    }

    if (uri && uri[0] && rr_uri_changed_for_webview(widget, uri)) {
        rr_log_webview_uri(uri, rr_webview_count, visible, mapped, royalroad,
                           allocation.width, allocation.height);
    }

    if (visible && mapped && royalroad && allocation.width > 0 &&
        allocation.height > 0) {
        rr_royalroad_url_seen = 1u;
    }
    if (!visible || !mapped || !royalroad) return;
    if (allocation.width <= 0 || allocation.height <= 0) {
        ++rr_webview_zero_area_count;
        return;
    }
    ++rr_visible_royalroad_views;
    if (!rr_selected_webview || area > rr_selected_area) {
        rr_selected_webview = widget;
        rr_selected_area = area;
    }
}

static unsigned int rr_utf8_width(unsigned char first) {
    if (first < 0x80u) return 1u;
    if (first >= 0xc2u && first <= 0xdfu) return 2u;
    if (first >= 0xe0u && first <= 0xefu) return 3u;
    if (first >= 0xf0u && first <= 0xf4u) return 4u;
    return 1u;
}

/* Collapse whitespace and keep complete UTF-8 sequences in a strict byte cap. */
static unsigned int rr_copy_bounded_sample(char *out, unsigned int capacity,
                                           const char *source) {
    unsigned int i = 0u, used = 0u;
    int pending_space = 0;
    if (!out || capacity == 0u) return 0u;
    out[0] = '\0';
    if (!source) return 0u;
    while (source[i] && used + 1u < capacity) {
        unsigned char first = (unsigned char)source[i];
        unsigned int width, j;
        if (first == ' ' || first == '\t' || first == '\r' ||
            first == '\n' || first == '\f') {
            pending_space = used ? 1 : 0;
            ++i;
            continue;
        }
        if (first < 0x20u || first == 0x7fu) {
            ++i;
            continue;
        }
        if (first == '"' || first == '\\') {
            if (pending_space && used + 2u < capacity) out[used++] = ' ';
            pending_space = 0;
            out[used++] = '\'';
            ++i;
            continue;
        }
        width = rr_utf8_width(first);
        for (j = 1u; j < width; ++j) {
            if (!source[i + j] ||
                (((unsigned char)source[i + j] & 0xc0u) != 0x80u)) {
                width = 1u;
                break;
            }
        }
        if (used + (pending_space ? 1u : 0u) + width >= capacity) break;
        if (pending_space && used) out[used++] = ' ';
        pending_space = 0;
        for (j = 0u; j < width; ++j) out[used++] = source[i + j];
        i += width;
        out[used] = '\0';
    }
    out[used] = '\0';
    return used;
}

static unsigned long rr_bounded_string_length(const char *value) {
    unsigned long length = 0ul;
    if (!value) return 0ul;
    while (value[length] && length < 1000000ul) ++length;
    return length;
}

/* Preserve complete UTF-8 code points while bounding full URI log lines. */
static unsigned int rr_copy_bounded_uri(char *out, unsigned int capacity,
                                        const char *source) {
    unsigned int i = 0u, used = 0u;
    if (!out || capacity == 0u) return 0u;
    out[0] = '\0';
    if (!source) return 0u;
    while (source[i] && used + 1u < capacity) {
        unsigned char first = (unsigned char)source[i];
        unsigned int width, j;
        if (first < 0x20u || first == 0x7fu) {
            out[used++] = '_';
            ++i;
            continue;
        }
        width = rr_utf8_width(first);
        for (j = 1u; j < width; ++j) {
            if (!source[i + j] ||
                (((unsigned char)source[i + j] & 0xc0u) != 0x80u)) {
                width = 1u;
                break;
            }
        }
        if (used + width + 1u > capacity) break;
        for (j = 0u; j < width; ++j) out[used++] = source[i + j];
        i += width;
    }
    out[used] = '\0';
    return used;
}

static void rr_log_webview_uri(const char *source, unsigned int index,
        unsigned int visible, unsigned int mapped, unsigned int royalroad_host,
        int width, int height) {
    char message[RR_URI_LOG_MAX + 512u];
    unsigned long source_bytes = rr_bounded_string_length(source);
    unsigned int used = 0u, copied;
    message[0] = '\0';
    rr_text(message, &used, sizeof(message), "RRWVPROBE v10 webview-uri process=");
    rr_text(message, &used, sizeof(message),
            rr_context && rr_context->process ? rr_context->process : "unknown");
    rr_text(message, &used, sizeof(message), " index=");
    rr_number(message, &used, sizeof(message), index);
    rr_text(message, &used, sizeof(message), " visible=");
    rr_number(message, &used, sizeof(message), visible);
    rr_text(message, &used, sizeof(message), " mapped=");
    rr_number(message, &used, sizeof(message), mapped);
    rr_text(message, &used, sizeof(message), " royalroad_host=");
    rr_number(message, &used, sizeof(message), royalroad_host);
    rr_text(message, &used, sizeof(message), " width=");
    rr_number(message, &used, sizeof(message),
              width > 0 ? (unsigned long)width : 0ul);
    rr_text(message, &used, sizeof(message), " height=");
    rr_number(message, &used, sizeof(message),
              height > 0 ? (unsigned long)height : 0ul);
    rr_text(message, &used, sizeof(message), " uri_bytes=");
    rr_number(message, &used, sizeof(message), source_bytes);
    rr_text(message, &used, sizeof(message), " uri_truncated=");
    rr_text(message, &used, sizeof(message),
            source_bytes > RR_URI_LOG_MAX ? "yes" : "no");
    rr_text(message, &used, sizeof(message), " uri=");
    copied = rr_copy_bounded_uri(message + used, RR_URI_LOG_MAX + 1u, source);
    if (copied) {
        used += copied;
    } else {
        rr_text(message, &used, sizeof(message), "(empty)");
    }
    rr_api->log(rr_context, RR_LOG_INFO, message);
}

static void rr_log_page_sample(const char *source_kind,
                               unsigned long source_bytes,
                               unsigned long chapter_matches,
                               const char *sample,
                               unsigned int sample_bytes) {
    char message[1280];
    unsigned int used = 0u;
    message[0] = '\0';
    rr_text(message, &used, sizeof(message), "RRWVPROBE v10 page-text result=found process=");
    rr_text(message, &used, sizeof(message),
            rr_context && rr_context->process ? rr_context->process : "unknown");
    rr_text(message, &used, sizeof(message), " host=royalroad.com");
    rr_text(message, &used, sizeof(message), " visible_rr_views=");
    rr_number(message, &used, sizeof(message), rr_visible_royalroad_views);
    rr_text(message, &used, sizeof(message), " selected_area=");
    rr_number(message, &used, sizeof(message), rr_selected_area);
    rr_text(message, &used, sizeof(message), " passes=");
    rr_number(message, &used, sizeof(message), rr_probe_passes);
    rr_text(message, &used, sizeof(message), " source=");
    rr_text(message, &used, sizeof(message), source_kind);
    rr_text(message, &used, sizeof(message), " source_bytes=");
    rr_number(message, &used, sizeof(message), source_bytes);
    rr_text(message, &used, sizeof(message), " chapter_content_matches=");
    rr_number(message, &used, sizeof(message), chapter_matches);
    rr_text(message, &used, sizeof(message), " sample_bytes=");
    rr_number(message, &used, sizeof(message), sample_bytes);
    rr_text(message, &used, sizeof(message), " sample=");
    rr_text(message, &used, sizeof(message), sample);
    rr_api->log(rr_context, RR_LOG_INFO, message);
}

static void rr_log_page_not_ready(const char *reason) {
    char message[512];
    unsigned int used = 0u;
    message[0] = '\0';
    rr_text(message, &used, sizeof(message), "RRWVPROBE v10 page-text result=not-ready process=");
    rr_text(message, &used, sizeof(message),
            rr_context && rr_context->process ? rr_context->process : "unknown");
    rr_text(message, &used, sizeof(message), " reason=");
    rr_text(message, &used, sizeof(message), reason);
    rr_text(message, &used, sizeof(message), " webkit_views=");
    rr_number(message, &used, sizeof(message), rr_webview_count);
    rr_text(message, &used, sizeof(message), " visible_rr_views=");
    rr_number(message, &used, sizeof(message), rr_visible_royalroad_views);
    rr_text(message, &used, sizeof(message), " passes=");
    rr_number(message, &used, sizeof(message), rr_probe_passes);
    rr_api->log(rr_context, RR_LOG_INFO, message);
}

static int rr_should_continue_probe(int sample_found, int required_apis_available) {
    return (!sample_found && required_apis_available) ? 1 : 0;
}

static int rr_should_log_wait_notice(unsigned int passes) {
    static unsigned int next_notice_pass = RR_WAIT_NOTICE_INTERVAL_PASSES;
    if (passes < next_notice_pass) return 0;
    next_notice_pass += RR_WAIT_REPEAT_INTERVAL_PASSES;
    return 1;
}

static int rr_claim_auto_upload(unsigned int *started) {
    if (!started || *started) return 0;
    *started = 1u;
    return 1;
}

/* Start the existing read-only collector without blocking either GTK loop.
 * KPPMainApp owns the single initial waiting-state upload, avoiding duplicate
 * reports from the two process instances. Either process may upload a sample.
 */
static int rr_should_start_followup_upload(const char *process,
        unsigned int passes, unsigned int already_started,
        unsigned int attempts, unsigned int success_started) {
    return rr_is_wait_upload_owner_for_process(process) &&
           passes >= RR_FOLLOWUP_UPLOAD_PASSES &&
           !already_started && !success_started &&
           attempts < RR_MAX_FOLLOWUP_UPLOAD_ATTEMPTS;
}

static void rr_start_followup_auto_diagnostic_upload(void) {
    if (!rr_should_start_followup_upload(
            rr_context ? rr_context->process : (const char *)0,
            rr_probe_passes, rr_followup_upload_started,
            rr_followup_upload_attempts, rr_success_upload_started)) {
        return;
    }
    ++rr_followup_upload_attempts;
    if (!rr_spawn_command_line_async) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 follow-up auto-upload unavailable: GLib spawn API missing");
        return;
    }
    if (rr_spawn_command_line_async(RR_AUTO_DIAGNOSTIC_COMMAND, (void **)0)) {
        rr_followup_upload_started = 1u;
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 auto-upload scheduled: two-minute follow-up runtime snapshot");
    } else {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 follow-up auto-upload failed to start; will retry on the next minute");
    }
}


static int rr_should_start_url_auto_upload(const char *process,
        unsigned int royalroad_url_seen, unsigned int passes,
        unsigned int already_started, unsigned int attempts,
        unsigned int last_attempt_pass, unsigned int success_started) {
    if (!rr_equal(process, "webreader") || !royalroad_url_seen ||
        already_started || success_started ||
        attempts >= RR_MAX_URL_UPLOAD_ATTEMPTS) {
        return 0;
    }
    if (attempts == 0u) return 1;
    return passes >= last_attempt_pass &&
           passes - last_attempt_pass >= RR_URL_UPLOAD_RETRY_PASSES;
}

static void rr_start_url_auto_diagnostic_upload(void) {
    if (!rr_should_start_url_auto_upload(
            rr_context ? rr_context->process : (const char *)0,
            rr_royalroad_url_seen, rr_probe_passes, rr_url_upload_started,
            rr_url_upload_attempts, rr_url_upload_last_attempt_pass,
            rr_success_upload_started)) {
        return;
    }
    ++rr_url_upload_attempts;
    rr_url_upload_last_attempt_pass = rr_probe_passes;
    if (!rr_spawn_command_line_async) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 URL auto-upload unavailable: GLib spawn API missing; will retry");
        return;
    }
    if (rr_spawn_command_line_async(RR_AUTO_DIAGNOSTIC_COMMAND, (void **)0)) {
        rr_url_upload_started = 1u;
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 auto-upload scheduled: first visible Royal Road URL detected");
    } else {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 URL auto-upload failed to start; will retry");
    }
}

static void rr_start_auto_diagnostic_upload(int sample_found) {
    unsigned int *started = sample_found
        ? &rr_success_upload_started : &rr_wait_upload_started;
    if (!sample_found && !rr_is_wait_upload_owner()) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 initial wait upload delegated to KPPMainApp");
        return;
    }
    if (!rr_claim_auto_upload(started)) return;
    if (!rr_spawn_command_line_async) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 auto-upload unavailable: GLib spawn API missing");
        return;
    }
    if (rr_spawn_command_line_async(RR_AUTO_DIAGNOSTIC_COMMAND, (void **)0)) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    sample_found
                    ? "RRWVPROBE v10 auto-upload scheduled: page-text sample captured"
                    : "RRWVPROBE v10 auto-upload scheduled: initial wait-state report");
    } else {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 auto-upload failed to start; manual collector remains available");
    }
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
        rr_consider_webview(widget);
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

    rr_widget_get_visible = (rr_widget_flag_fn)dlsym(
        RR_RTLD_DEFAULT, "gtk_widget_get_visible");
    rr_widget_get_mapped = (rr_widget_flag_fn)dlsym(
        RR_RTLD_DEFAULT, "gtk_widget_get_mapped");
    rr_widget_get_allocation = (rr_widget_allocation_fn)dlsym(
        RR_RTLD_DEFAULT, "gtk_widget_get_allocation");
    rr_webview_get_uri = (rr_webview_uri_fn)dlsym(
        RR_RTLD_DEFAULT, "webkit_web_view_get_uri");
    rr_webview_get_document = (rr_webview_document_fn)dlsym(
        RR_RTLD_DEFAULT, "webkit_web_view_get_dom_document");
    rr_document_get_body = (rr_document_body_fn)dlsym(
        RR_RTLD_DEFAULT, "webkit_dom_document_get_body");
    rr_dom_node_get_text = (rr_dom_text_content_fn)dlsym(
        RR_RTLD_DEFAULT, "webkit_dom_node_get_text_content");
    rr_document_get_elements_by_class = (rr_document_elements_by_class_fn)dlsym(
        RR_RTLD_DEFAULT, "webkit_dom_document_get_elements_by_class_name");
    rr_collection_get_length = (rr_collection_length_fn)dlsym(
        RR_RTLD_DEFAULT, "webkit_dom_html_collection_get_length");
    rr_collection_get_item = (rr_collection_item_fn)dlsym(
        RR_RTLD_DEFAULT, "webkit_dom_html_collection_item");
    rr_object_unref = (rr_object_unref_fn)dlsym(RR_RTLD_DEFAULT, "g_object_unref");
    rr_g_free = (rr_free_fn)dlsym(RR_RTLD_DEFAULT, "g_free");
    rr_timeout_add = (rr_timeout_add_fn)dlsym(RR_RTLD_DEFAULT, "g_timeout_add");
    rr_spawn_command_line_async = (rr_spawn_command_line_async_fn)dlsym(
        RR_RTLD_DEFAULT, "g_spawn_command_line_async");
}

/* Poll every 2.5 seconds; log a full URI only when a WebView navigates. */
static int rr_probe_tick(void *unused) {
    struct rr_glist *windows;
    struct rr_glist *item;
    void *document;
    void *body;
    void *collection;
    void *chapter_node;
    char *body_text;
    char sample[RR_TEXT_SAMPLE_MAX + 1u];
    unsigned long body_bytes;
    unsigned long chapter_matches;
    unsigned int sample_bytes;
    const char *sample_source;
    (void)unused;

    ++rr_probe_passes;
    rr_reset_uri_seen_flags();
    rr_window_count = 0u;
    rr_widget_count = 0u;
    rr_webview_count = 0u;
    rr_webview_visible_count = 0u;
    rr_webview_mapped_count = 0u;
    rr_webview_visible_mapped_count = 0u;
    rr_webview_uri_set_count = 0u;
    rr_webview_royalroad_host_count = 0u;
    rr_webview_zero_area_count = 0u;
    rr_truncated = 0u;
    rr_type_sample_count = 0u;
    rr_type_sample_overflow = 0u;
    rr_candidate_type_count = 0u;
    rr_visible_royalroad_views = 0u;
    rr_selected_area = 0ul;
    rr_selected_webview = (void *)0;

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
    rr_prune_unseen_uri_webviews();

    if (rr_selected_webview && rr_webview_get_document &&
        rr_document_get_body && rr_dom_node_get_text && rr_g_free) {
        document = rr_webview_get_document(rr_selected_webview);
        body = document ? rr_document_get_body(document) : (void *)0;
        body_text = (char *)0;
        body_bytes = 0ul;
        chapter_matches = 0ul;
        sample_source = "body-fallback";

        /* Prefer the chapter element; keep the bounded body fallback if the
         * Kindle's legacy WebKit does not export the collection APIs. */
        if (document && rr_document_get_elements_by_class &&
            rr_collection_get_length && rr_collection_get_item && rr_object_unref) {
            collection = rr_document_get_elements_by_class(document, "chapter-content");
            chapter_matches = collection ? rr_collection_get_length(collection) : 0ul;
            if (chapter_matches > 0ul) {
                chapter_node = rr_collection_get_item(collection, 0ul);
                if (chapter_node) {
                    body_text = rr_dom_node_get_text(chapter_node);
                    sample_source = "chapter-content";
                    rr_object_unref(chapter_node);
                }
            }
            if (collection) rr_object_unref(collection);
        }
        if (!body_text && body) body_text = rr_dom_node_get_text(body);
        body_bytes = rr_bounded_string_length(body_text);
        sample_bytes = rr_copy_bounded_sample(sample, sizeof(sample), body_text);
        if (body_text) rr_g_free(body_text);
        if (sample_bytes >= RR_MIN_BODY_BYTES) {
            rr_log_symbols_and_scan("found");
            rr_log_page_sample(sample_source, body_bytes, chapter_matches,
                               sample, sample_bytes);
            rr_start_auto_diagnostic_upload(1);
            return 0;
        }
    }

    if (rr_probe_passes < RR_WAIT_NOTICE_INTERVAL_PASSES) return 1;

    if (!rr_widget_get_visible || !rr_widget_get_mapped ||
        !rr_widget_get_allocation || !rr_webview_get_uri) {
        if (rr_should_log_wait_notice(rr_probe_passes)) {
            rr_log_symbols_and_scan("visibility-or-uri-api-unavailable");
            rr_log_page_not_ready("required-gtk-or-uri-api-missing");
            rr_start_auto_diagnostic_upload(0);
        }
        return rr_should_continue_probe(0, 0);
    }
    if (!rr_webview_get_document || !rr_document_get_body ||
        !rr_dom_node_get_text || !rr_g_free) {
        if (rr_should_log_wait_notice(rr_probe_passes)) {
            rr_log_symbols_and_scan("dom-api-unavailable");
            rr_log_page_not_ready("required-dom-api-missing");
            rr_start_auto_diagnostic_upload(0);
            rr_start_followup_auto_diagnostic_upload();
        }
        /* URI and GTK inspection still work; keep collecting full URLs even
         * when this WebKit build lacks the legacy DOM text APIs. */
        rr_start_url_auto_diagnostic_upload();
        return rr_should_continue_probe(0, 1);
    }

    rr_start_url_auto_diagnostic_upload();

    if (rr_should_log_wait_notice(rr_probe_passes)) {
        if (!rr_webview_count) {
            rr_log_symbols_and_scan("no-webkit-widgets-found");
            rr_log_page_not_ready("no-webkit-views-in-widget-tree");
        } else if (!rr_webview_uri_set_count) {
            rr_log_symbols_and_scan("webkit-uris-empty");
            rr_log_page_not_ready("webkit-view-uri-empty");
        } else if (!rr_webview_royalroad_host_count) {
            rr_log_symbols_and_scan("no-royalroad-host-webview");
            rr_log_page_not_ready("webkit-uris-present-but-none-match-royalroad");
        } else if (!rr_visible_royalroad_views) {
            rr_log_symbols_and_scan("royalroad-view-not-visible-or-unmapped");
            rr_log_page_not_ready("royalroad-host-present-but-view-not-visible-mapped-or-sized");
        } else {
            rr_log_symbols_and_scan("royalroad-body-not-ready");
            rr_log_page_not_ready("body-text-empty-or-too-short");
        }
        rr_start_auto_diagnostic_upload(0);
        rr_start_followup_auto_diagnostic_upload();
    }

    /* Keep watching indefinitely after the first minute; navigation may happen later. */
    return rr_should_continue_probe(0, 1);
}

static int rr_start_probe(void *unused) {
    (void)unused;

    if (!rr_context->process ||
        !rr_is_supported_process_name(rr_context->process)) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 skipped: KPPMainApp and WebReader only");
        return 0;
    }

    rr_resolve_scan_apis();
    rr_used_container_forall = rr_container_forall ? 1u : 0u;
    if (!rr_window_list || (!rr_container_forall && !rr_children) ||
        !rr_list_free || !rr_container_type || !rr_is_a || !rr_type_name) {
        rr_log_symbols_and_scan("gtk-api-unavailable");
        rr_log_page_not_ready("gtk-widget-tree-api-missing");
        rr_start_auto_diagnostic_upload(0);
        return 0;
    }
    if (!rr_timeout_add) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 notice: timeout API missing; using one immediate page-text pass");
        rr_probe_tick((void *)0);
        if (!rr_success_upload_started && !rr_wait_upload_started)
            rr_start_auto_diagnostic_upload(0);
        return 0;
    }

    rr_probe_passes = 0u;
    {
        char message[256];
        unsigned int used = 0u;
        message[0] = '\0';
        rr_text(message, &used, sizeof(message),
                "RRWVPROBE v10 initialised in process=");
        rr_text(message, &used, sizeof(message), rr_context->process);
        rr_text(message, &used, sizeof(message),
                "; monitoring for a visible Royal Road page-text sample");
        rr_api->log(rr_context, RR_LOG_INFO, message);
    }
    rr_timeout_add(RR_PROBE_INTERVAL_MS, rr_probe_tick, (void *)0);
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

    if (!context->process || !rr_is_supported_process_name(context->process)) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 skipped: unsupported process context");
        return 0;
    }

    rr_spawn_command_line_async = (rr_spawn_command_line_async_fn)dlsym(
        RR_RTLD_DEFAULT, "g_spawn_command_line_async");
    idle_add = (rr_idle_add_fn)dlsym(RR_RTLD_DEFAULT, "g_idle_add");
    rr_used_container_forall = 0u;
    if (!idle_add) {
        rr_api->log(rr_context, RR_LOG_INFO,
                    "RRWVPROBE v10 result=glib-idle-unavailable");
        rr_start_auto_diagnostic_upload(0);
        return 0;
    }

    rr_api->log(rr_context, RR_LOG_INFO,
                "RRWVPROBE v10 initialised; persistent KPPMainApp/WebReader Royal Road page-text monitor scheduled");
    idle_add(rr_start_probe, (void *)0);
    return 0;
}
