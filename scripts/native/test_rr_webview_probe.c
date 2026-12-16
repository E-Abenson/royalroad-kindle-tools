/*
 * Host-side tests for the bounded WebReader Royal Road text probe.
 * Include the implementation so its private pure helpers can be exercised
 * without GTK/WebKit or a Kindle device.
 */
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "rr_webview_probe.c"

static void test_supported_process_targets(void) {
    assert(rr_is_supported_process_name("kppmainapp"));
    assert(rr_is_supported_process_name("KPPMainApp"));
    assert(rr_is_supported_process_name("webreader"));
    assert(rr_is_kppmainapp_process_name("kppmainapp"));
    assert(rr_is_kppmainapp_process_name("KPPMainApp"));
    assert(rr_is_wait_upload_owner_for_process("kppmainapp"));
    assert(rr_is_wait_upload_owner_for_process("KPPMainApp"));
    assert(!rr_is_wait_upload_owner_for_process("webreader"));
    assert(!rr_is_supported_process_name("kindle_browser"));
    assert(!rr_is_supported_process_name("mesquite"));
    assert(!rr_is_supported_process_name((const char *)0));
}

static void test_persistent_monitor_decisions(void) {
    assert(rr_should_continue_probe(0, 1) == 1);
    assert(rr_should_continue_probe(1, 1) == 0);
    assert(rr_should_continue_probe(0, 0) == 0);

    assert(rr_should_log_wait_notice(23u) == 0);
    assert(rr_should_log_wait_notice(24u) == 1);
    assert(rr_should_log_wait_notice(25u) == 0);
    assert(rr_should_log_wait_notice(47u) == 0);
    assert(rr_should_log_wait_notice(48u) == 1);
    assert(rr_should_log_wait_notice(49u) == 0);
    assert(rr_should_log_wait_notice(71u) == 0);
    assert(rr_should_log_wait_notice(72u) == 1);
    assert(rr_should_log_wait_notice(73u) == 0);
    assert(rr_should_log_wait_notice(95u) == 0);
    assert(rr_should_log_wait_notice(96u) == 1);
}

static void test_followup_upload_is_delayed_and_bounded(void) {
    assert(!rr_should_start_followup_upload("kppmainapp", 47u, 0u, 0u, 0u));
    assert(rr_should_start_followup_upload("kppmainapp", 48u, 0u, 0u, 0u));
    assert(!rr_should_start_followup_upload("webreader", 48u, 0u, 0u, 0u));
    assert(!rr_should_start_followup_upload("kppmainapp", 48u, 1u, 0u, 0u));
    assert(!rr_should_start_followup_upload("kppmainapp", 48u, 0u, 0u, 1u));
    assert(rr_should_start_followup_upload("kppmainapp", 72u, 0u, 1u, 0u));
    assert(rr_should_start_followup_upload("kppmainapp", 96u, 0u, 2u, 0u));
    assert(!rr_should_start_followup_upload("kppmainapp", 120u, 0u, 3u, 0u));
}


static void test_url_upload_is_triggered_once_when_webreader_sees_royalroad(void) {
    assert(!rr_should_start_url_auto_upload("kppmainapp", 1u, 1u, 0u, 0u, 0u, 0u));
    assert(!rr_should_start_url_auto_upload("webreader", 0u, 1u, 0u, 0u, 0u, 0u));
    assert(rr_should_start_url_auto_upload("webreader", 1u, 1u, 0u, 0u, 0u, 0u));

    /* A failed spawn may retry once per minute, but never more than three times. */
    assert(!rr_should_start_url_auto_upload("webreader", 1u, 23u, 0u, 1u, 1u, 0u));
    assert(rr_should_start_url_auto_upload("webreader", 1u, 25u, 0u, 1u, 1u, 0u));
    assert(rr_should_start_url_auto_upload("webreader", 1u, 49u, 0u, 2u, 25u, 0u));
    assert(!rr_should_start_url_auto_upload("webreader", 1u, 73u, 0u, 3u, 49u, 0u));

    /* Do not send a redundant URL-only report after a successful sample upload. */
    assert(!rr_should_start_url_auto_upload("webreader", 1u, 100u, 0u, 0u, 0u, 1u));
    assert(!rr_should_start_url_auto_upload("webreader", 1u, 100u, 1u, 0u, 0u, 0u));
}

static void test_auto_upload_one_shot_guards(void) {
    unsigned int wait_started = 0u;
    unsigned int success_started = 0u;
    assert(rr_claim_auto_upload(&wait_started) == 1);
    assert(wait_started == 1u);
    assert(rr_claim_auto_upload(&wait_started) == 0);
    assert(rr_claim_auto_upload(&success_started) == 1);
    assert(success_started == 1u);
    assert(rr_claim_auto_upload(&success_started) == 0);
    assert(strcmp(RR_AUTO_DIAGNOSTIC_COMMAND,
                  "/bin/sh /mnt/us/documents/KPP-WebKit-Process-Check.sh --auto") == 0);
}

static void test_royalroad_host_matching(void) {
    assert(rr_is_royalroad_uri("https://www.royalroad.com/fiction/123"));
    assert(rr_is_royalroad_uri("https://royalroad.com/fiction/123"));
    assert(rr_is_royalroad_uri("http://ROYALROAD.COM:8080/path"));
    assert(rr_is_royalroad_uri("HTTPS://WWW.ROYALROAD.COM"));
    assert(!rr_is_royalroad_uri("https://evil.royalroad.com/fiction/123"));
    assert(!rr_is_royalroad_uri("https://royalroad.com.evil.example/"));
    assert(!rr_is_royalroad_uri("https://notroyalroad.com/"));
    assert(!rr_is_royalroad_uri("https://www.royalroad.com.evil.example/"));
    assert(!rr_is_royalroad_uri("https://www.royalroad.com@evil.example/"));
    assert(!rr_is_royalroad_uri("file:///royalroad.com"));
    assert(!rr_is_royalroad_uri((const char *)0));
}

static void test_whitespace_and_quote_normalization(void) {
    const char *input = "  Royal Road\n chapter\ttext  \"quoted\" \\ path ";
    char output[RR_TEXT_SAMPLE_MAX + 1u];
    unsigned int used = rr_copy_bounded_sample(output, sizeof(output), input);
    assert(used == strlen("Royal Road chapter text 'quoted' ' path"));
    assert(strcmp(output, "Royal Road chapter text 'quoted' ' path") == 0);
}

static void test_sample_byte_cap(void) {
    char input[2048];
    char output[RR_TEXT_SAMPLE_MAX + 1u];
    unsigned int used;
    memset(input, 'A', sizeof(input) - 1u);
    input[sizeof(input) - 1u] = '\0';
    used = rr_copy_bounded_sample(output, sizeof(output), input);
    assert(used == RR_TEXT_SAMPLE_MAX);
    assert(strlen(output) == RR_TEXT_SAMPLE_MAX);
    assert(output[RR_TEXT_SAMPLE_MAX - 1u] == 'A');
    assert(output[RR_TEXT_SAMPLE_MAX] == '\0');
}

static void test_utf8_sequence_is_not_split(void) {
    const char input[] = "A\xe2\x80\xa6" "B";
    char output[RR_TEXT_SAMPLE_MAX + 1u];
    unsigned int used = rr_copy_bounded_sample(output, sizeof(output), input);
    assert(used == 5u);
    assert(memcmp(output, input, sizeof(input)) == 0);
}

static char captured_uri_log[RR_URI_LOG_MAX + 512u];

static void capture_uri_log(const struct kppmod_context_v2 *context,
                            int level, const char *message) {
    (void)context;
    (void)level;
    if (!message) {
        captured_uri_log[0] = '\0';
        return;
    }
    snprintf(captured_uri_log, sizeof(captured_uri_log), "%s", message);
}

static void test_uri_change_detection_logs_only_navigation_changes(void) {
    static int widget_a, widget_b;
    const char *first =
        "https://www.royalroad.com/fiction/12345/example/chapter/67890/"
        "chapter-title?token=diagnostic-value&filter=all#chapter";
    const char *second =
        "https://www.royalroad.com/fiction/12345/example/chapter/67891/next";
    rr_uri_seen_count = 0u;
    rr_uri_seen_overflow = 0u;

    rr_reset_uri_seen_flags();
    assert(rr_uri_changed_for_webview(&widget_a, first) == 1);
    assert(rr_uri_changed_for_webview(&widget_a, first) == 0);
    assert(rr_uri_changed_for_webview(&widget_a, second) == 1);
    assert(rr_uri_changed_for_webview(&widget_a, second) == 0);
    assert(rr_uri_changed_for_webview(&widget_b, first) == 1);
    assert(rr_uri_seen_count == 2u);
    assert(rr_uri_seen_overflow == 0u);

    /* The second scan sees only widget_a; prune the destroyed widget_b. */
    rr_reset_uri_seen_flags();
    assert(rr_uri_changed_for_webview(&widget_a, second) == 0);
    rr_prune_unseen_uri_webviews();
    assert(rr_uri_seen_count == 1u);
    assert(rr_uri_seen[0].widget == &widget_a);

    /* A recreated WebView can now be tracked and its URL logged again. */
    rr_reset_uri_seen_flags();
    assert(rr_uri_changed_for_webview(&widget_b, first) == 1);
    assert(rr_uri_seen_count == 2u);
}

static void test_full_uri_is_logged_with_path_query_and_fragment(void) {
    static const char url[] =
        "https://www.royalroad.com/fiction/12345/example/chapter/67890/"
        "chapter-title?token=diagnostic-value&filter=all#chapter";
    struct kppmod_api_v2 api = {
        2u, sizeof(api), capture_uri_log,
        (int (*)(const struct kppmod_context_v2 *, const char *, const void *))0
    };
    struct kppmod_context_v2 context = {
        2u, sizeof(context), "test", (const char *)0, "webreader",
        (const char *)0, (void *)0
    };

    rr_api = &api;
    rr_context = &context;
    captured_uri_log[0] = '\0';

    rr_log_webview_uri(url, 2u, 1u, 1u, 1u, 600, 800);

    assert(strstr(captured_uri_log, url) != (char *)0);
    assert(strstr(captured_uri_log, "uri_truncated=no") != (char *)0);
    assert(strstr(captured_uri_log, "royalroad_host=1") != (char *)0);
    assert(strstr(captured_uri_log, "process=webreader") != (char *)0);
}

static void test_uri_log_is_bounded_and_sanitizes_controls(void) {
    char output[32];
    char long_uri[64];
    unsigned int used;

    memset(long_uri, 'x', sizeof(long_uri) - 1u);
    long_uri[sizeof(long_uri) - 1u] = '\0';

    used = rr_copy_bounded_uri(output, sizeof(output), "https://a/line\nb");
    assert(strcmp(output, "https://a/line_b") == 0);
    assert(used == strlen(output));

    used = rr_copy_bounded_uri(output, sizeof(output), long_uri);
    assert(used == sizeof(output) - 1u);
    assert(strlen(output) == sizeof(output) - 1u);
    assert(strcmp(output, long_uri) != 0);
}

int main(void) {
    test_supported_process_targets();
    test_persistent_monitor_decisions();
    test_followup_upload_is_delayed_and_bounded();
    test_url_upload_is_triggered_once_when_webreader_sees_royalroad();
    test_auto_upload_one_shot_guards();
    test_royalroad_host_matching();
    test_uri_change_detection_logs_only_navigation_changes();
    test_full_uri_is_logged_with_path_query_and_fragment();
    test_uri_log_is_bounded_and_sanitizes_controls();
    test_whitespace_and_quote_normalization();
    test_sample_byte_cap();
    test_utf8_sequence_is_not_split();
    puts("KPPMainApp/WebReader lowercase KPP job targeting, persistent monitoring, predicate diagnostics, automatic upload triggers and bounded text tests passed.");
    return 0;
}
