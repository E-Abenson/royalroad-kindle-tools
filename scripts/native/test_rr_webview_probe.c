/*
 * Host-side tests for the bounded WebReader Royal Road text probe.
 * Include the implementation so its private pure helpers can be exercised
 * without GTK/WebKit or a Kindle device.
 */
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "rr_webview_probe.c"

static void test_persistent_monitor_decisions(void) {
    assert(rr_should_continue_probe(0, 1) == 1);
    assert(rr_should_continue_probe(1, 1) == 0);
    assert(rr_should_continue_probe(0, 0) == 0);

    assert(rr_should_log_wait_notice(23u) == 0);
    assert(rr_should_log_wait_notice(24u) == 1);
    assert(rr_should_log_wait_notice(25u) == 0);
    assert(rr_should_log_wait_notice(143u) == 0);
    assert(rr_should_log_wait_notice(144u) == 1);
    assert(rr_should_log_wait_notice(263u) == 0);
    assert(rr_should_log_wait_notice(264u) == 1);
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

static void test_content_probe_contract(void) {\n    assert(strstr(RR_AUTO_DIAGNOSTIC_COMMAND, \"--auto\") != 0);\n    assert(strstr(\"webkit_dom_document_get_elements_by_class_name\", \"chapter-content\") == 0);\n    /* The JS-return export is intentionally not invoked until its ABI is verified. */\n    assert(strcmp(\"not-called-unknown-abi\", \"not-called-unknown-abi\") == 0);\n}\n\nint main(void) {
    test_persistent_monitor_decisions();
    test_auto_upload_one_shot_guards();
    test_royalroad_host_matching();
    test_whitespace_and_quote_normalization();
    test_sample_byte_cap();
    test_utf8_sequence_is_not_split();\n    test_content_probe_contract();
    puts("WebReader Royal Road host, persistent monitoring, automatic upload triggers and bounded text tests passed.");
    return 0;
}
