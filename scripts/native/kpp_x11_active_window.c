/*
 * Read-only X11 active-window probe for Kindle ARMHF.
 *
 * Reads only _NET_ACTIVE_WINDOW (or X input focus as a fallback),
 * _NET_WM_PID, and WM_CLASS. It never requests WM_NAME, titles, page data,
 * or any browser/application-private property.
 *
 * This is intentionally linked without libc. The Kindle supplies libX11.so.6
 * and the ARMHF dynamic loader; a tiny _start entrypoint performs exit via
 * the Linux ARM EABI syscall ABI.
 */

typedef struct _XDisplay Display;
typedef unsigned long XID;
typedef XID Window;
typedef XID Atom;

extern Display *XOpenDisplay(const char *);
extern int XCloseDisplay(Display *);
extern Window XDefaultRootWindow(Display *);
extern Atom XInternAtom(Display *, const char *, int);
extern int XGetWindowProperty(Display *, Window, Atom, long, long, int, Atom,
                              Atom *, int *, unsigned long *, unsigned long *,
                              unsigned char **);
extern int XGetInputFocus(Display *, Window *, int *);
extern int XQueryTree(Display *, Window, Window *, Window *, Window **,
                      unsigned int *);
extern int XFree(void *);

/* Export the initial process environment for libc routines called by Xlib. */
char **environ;
char **__environ;

static long write_stdout(const char *buffer, unsigned long length) {
    register long r0 __asm__("r0") = 1;
    register const char *r1 __asm__("r1") = buffer;
    register unsigned long r2 __asm__("r2") = length;
    register long r7 __asm__("r7") = 4;
    __asm__ volatile("svc 0"
                     : "+r"(r0)
                     : "r"(r1), "r"(r2), "r"(r7)
                     : "memory");
    return r0;
}

#define OUTPUT_CAPACITY 4096u
#define MAX_CLIENT_WINDOWS 24u

static void append_text(char *buffer, unsigned long *length, const char *text) {
    while (*text && *length + 1u < OUTPUT_CAPACITY) {
        buffer[(*length)++] = *text++;
    }
}

static void append_decimal(char *buffer, unsigned long *length,
                           unsigned long value) {
    static const unsigned long divisors[] = {
        1000000000UL, 100000000UL, 10000000UL, 1000000UL, 100000UL,
        10000UL, 1000UL, 100UL, 10UL, 1UL
    };
    int started = 0;
    unsigned int i;

    for (i = 0; i < 10; i++) {
        unsigned int digit = 0;
        while (value >= divisors[i]) {
            value -= divisors[i];
            digit++;
        }
        if (digit || started || i == 9) {
            if (*length + 1u >= OUTPUT_CAPACITY) return;
            buffer[(*length)++] = (char)('0' + digit);
            started = 1;
        }
    }
}

/*
 * Read one named property. For CARDINAL/WINDOW properties, return the first
 * 32-bit item. For WM_CLASS, copy its two NUL-delimited strings into a
 * printable, single-line, delimiter-safe form. No other property is read.
 */
static unsigned long read_property(Display *display, Window window,
                                   const char *property_name,
                                   int want_class, char *class_output,
                                   unsigned long class_capacity) {
    Atom property = XInternAtom(display, property_name, 0);
    Atom actual_type = 0;
    int actual_format = 0;
    unsigned long item_count = 0;
    unsigned long bytes_after = 0;
    unsigned char *data = (unsigned char *)0;
    unsigned long result = 0;

    if (!property) {
        return 0;
    }

    if (XGetWindowProperty(display, window, property, 0, 32, 0, 0,
                           &actual_type, &actual_format, &item_count,
                           &bytes_after, &data) != 0 || !data || !item_count) {
        if (data) {
            XFree(data);
        }
        return 0;
    }

    if (want_class && actual_format == 8) {
        unsigned long input_index;
        unsigned long output_index = 0;
        for (input_index = 0;
             input_index < item_count && output_index + 1 < class_capacity;
             input_index++) {
            unsigned char ch = data[input_index];
            if (ch == 0) {
                if (output_index && class_output[output_index - 1] != ',') {
                    class_output[output_index++] = ',';
                }
            } else if (ch >= 32 && ch <= 126 && ch != '|' && ch != '\\') {
                class_output[output_index++] = (char)ch;
            } else {
                class_output[output_index++] = '_';
            }
        }
        while (output_index && class_output[output_index - 1] == ',') {
            output_index--;
        }
        class_output[output_index] = 0;
    } else if (!want_class && actual_format == 32) {
        result = ((unsigned long *)data)[0];
    }

    XFree(data);
    return result;
}

static void append_client_record(Display *display, Window window,
                                  Window active_window, char *output,
                                  unsigned long *output_length) {
    char class_name[96];
    unsigned long pid;
    class_name[0] = 0;
    pid = read_property(display, window, "_NET_WM_PID", 0,
                        (char *)0, 0);
    read_property(display, window, "WM_CLASS", 1,
                  class_name, sizeof(class_name));

    append_text(output, output_length, "X11_CLIENT id=");
    append_decimal(output, output_length, window);
    append_text(output, output_length, " pid=");
    if (pid) append_decimal(output, output_length, pid);
    else append_text(output, output_length, "unavailable");
    append_text(output, output_length, " class=");
    append_text(output, output_length, class_name[0] ? class_name : "unavailable");
    append_text(output, output_length, " active=");
    append_text(output, output_length, window == active_window ? "yes\n" : "no\n");
}

/* Read a bounded list of top-level client identities, never their titles. */
static void append_client_inventory(Display *display, Window root_window,
                                    Window active_window, char *output,
                                    unsigned long *output_length) {
    Atom property = XInternAtom(display, "_NET_CLIENT_LIST", 0);
    Atom actual_type = 0;
    int actual_format = 0;
    unsigned long item_count = 0;
    unsigned long bytes_after = 0;
    unsigned char *data = (unsigned char *)0;

    if (property &&
        XGetWindowProperty(display, root_window, property, 0, 64, 0, 0,
                           &actual_type, &actual_format, &item_count,
                           &bytes_after, &data) == 0 &&
        data && actual_format == 32 && item_count) {
        unsigned long index;
        unsigned long captured = item_count < MAX_CLIENT_WINDOWS
                                     ? item_count : MAX_CLIENT_WINDOWS;
        append_text(output, output_length, "X11_CLIENT_SOURCE=NET_CLIENT_LIST total=");
        append_decimal(output, output_length, item_count);
        append_text(output, output_length, " captured=");
        append_decimal(output, output_length, captured);
        append_text(output, output_length, "\n");
        for (index = 0; index < captured; ++index) {
            Window window = ((Window *)data)[index];
            append_client_record(display, window, active_window,
                                 output, output_length);
        }
        XFree(data);
        return;
    }
    if (data) XFree(data);

    {
        Window tree_root = 0;
        Window parent = 0;
        Window *children = (Window *)0;
        unsigned int child_count = 0;
        if (XQueryTree(display, root_window, &tree_root, &parent,
                       &children, &child_count)) {
            unsigned long index;
            unsigned long captured = child_count < MAX_CLIENT_WINDOWS
                                         ? child_count : MAX_CLIENT_WINDOWS;
            append_text(output, output_length, "X11_CLIENT_SOURCE=ROOT_CHILDREN total=");
            append_decimal(output, output_length, child_count);
            append_text(output, output_length, " captured=");
            append_decimal(output, output_length, captured);
            append_text(output, output_length, "\n");
            for (index = 0; index < captured; ++index) {
                append_client_record(display, children[index], active_window,
                                     output, output_length);
            }
            if (children) XFree(children);
            return;
        }
    }
    append_text(output, output_length, "X11_CLIENT_SOURCE=unavailable\n");
}

int main(int argc, char **argv, char **environment) {
    char output[OUTPUT_CAPACITY];
    char window_class[96];
    unsigned long output_length = 0;
    Window active_window = 0;
    Window root_window;
    Window focused_window = 0;
    unsigned long process_id = 0;
    int revert_to = 0;
    const char *source = "NET_ACTIVE_WINDOW";
    Display *display;
    Window current_window;
    int depth;

    (void)argc;
    (void)argv;
    environ = environment;
    __environ = environment;
    window_class[0] = 0;

    /* The Kindle browser UI uses display :0; pass it explicitly so this
       freestanding helper does not need libc environment initialization. */
    display = XOpenDisplay(":0");
    if (!display) {
        append_text(output, &output_length,
                    "X11_ACTIVE_WINDOW unavailable reason=display-open-failed\n");
        write_stdout(output, output_length);
        return 2;
    }

    root_window = XDefaultRootWindow(display);
    active_window = read_property(display, root_window,
                                  "_NET_ACTIVE_WINDOW", 0,
                                  (char *)0, 0);

    if (!active_window) {
        XGetInputFocus(display, &focused_window, &revert_to);
        active_window = focused_window;
        source = "INPUT_FOCUS";
        if (!active_window || active_window == 1) {
            active_window = root_window;
        }
    }

    append_client_inventory(display, root_window, active_window,
                            output, &output_length);

    current_window = active_window;
    for (depth = 0; current_window && depth < 10; depth++) {
        if (!process_id) {
            process_id = read_property(display, current_window,
                                       "_NET_WM_PID", 0,
                                       (char *)0, 0);
        }
        if (!window_class[0]) {
            read_property(display, current_window, "WM_CLASS", 1,
                          window_class, sizeof(window_class));
        }
        if (process_id && window_class[0]) {
            break;
        }

        {
            Window tree_root = 0;
            Window parent = 0;
            Window *children = (Window *)0;
            unsigned int child_count = 0;
            if (!XQueryTree(display, current_window, &tree_root, &parent,
                            &children, &child_count)) {
                break;
            }
            if (children) {
                XFree(children);
            }
            if (!parent || parent == current_window) {
                break;
            }
            current_window = parent;
            if (current_window == tree_root) {
                break;
            }
        }
    }

    append_text(output, &output_length, "X11_ACTIVE_WINDOW id=");
    append_decimal(output, &output_length, active_window);
    append_text(output, &output_length, " pid=");
    if (process_id) {
        append_decimal(output, &output_length, process_id);
    } else {
        append_text(output, &output_length, "unavailable");
    }
    append_text(output, &output_length, " class=");
    append_text(output, &output_length,
                window_class[0] ? window_class : "unavailable");
    append_text(output, &output_length, " source=");
    append_text(output, &output_length, source);
    append_text(output, &output_length, "\n");

    write_stdout(output, output_length);
    XCloseDisplay(display);
    return process_id ? 0 : 3;
}
