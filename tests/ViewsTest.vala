/* The setup pages driven as a person would, with stand-ins for hostnamed, polkit and pkexec */

[CCode (cname = "g_assert_cmpint", cheader_filename = "glib.h")]
extern void assert_cmpint64 (int64 n1, CompareOperator cmp, int64 n2);

delegate bool Condition ();

void wait_for (owned Condition done) {
    var until = get_monotonic_time () + 10 * TimeSpan.SECOND;
    while (!done ()) {
        assert_cmpint64 (get_monotonic_time (), CompareOperator.LT, until);
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (1000);
        }
    }
}

void settle () {
    var until = get_monotonic_time () + 200 * TimeSpan.MILLISECOND;
    wait_for (() => get_monotonic_time () > until);
}

void walk (Gtk.Widget widget, Type type, GenericArray<Gtk.Widget> found) {
    if (widget.get_type ().is_a (type)) {
        found.add (widget);
    }
    for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        walk (child, type, found);
    }
}

GenericArray<Gtk.Widget> find_all (Gtk.Widget root, Type type) {
    var found = new GenericArray<Gtk.Widget> ();
    walk (root, type, found);
    return found;
}

bool has_text (Gtk.Widget root, string part) {
    var labels = find_all (root, typeof (Gtk.Label));
    for (var i = 0; i < labels.length; i++) {
        if (part in ((Gtk.Label) labels[i]).label) {
            return true;
        }
    }
    return false;
}

Gtk.Button button (Gtk.Widget root, string label) {
    var buttons = find_all (root, typeof (Gtk.Button));
    for (var i = 0; i < buttons.length; i++) {
        if (((Gtk.Button) buttons[i]).label == label) {
            return (Gtk.Button) buttons[i];
        }
    }
    assert_not_reached ();
}

Gtk.Entry field (Gtk.Widget root, string heading) {
    var headers = find_all (root, typeof (Granite.HeaderLabel));
    for (var i = 0; i < headers.length; i++) {
        var header = (Granite.HeaderLabel) headers[i];
        if (header.label == heading) {
            return (Gtk.Entry) header.mnemonic_widget;
        }
    }
    assert_not_reached ();
}

/* Puts a page in a window, as MainWindow does */
Gtk.Window show (Adw.NavigationPage page) {
    var navigation = new Adw.NavigationView ();
    navigation.add (page);
    var window = new Gtk.Window () { child = navigation, default_width = 850, default_height = 600 };
    window.present ();
    return window;
}

Granite.MessageDialog? message_dialog () {
    var windows = Gtk.Window.get_toplevels ();
    for (uint i = 0; i < windows.get_n_items (); i++) {
        var dialog = windows.get_item (i) as Granite.MessageDialog;
        if (dialog != null && dialog.visible) {
            return dialog;
        }
    }
    return null;
}

string work_dir;

/* The page a case looks at, and its window: made by the fixtures below */
Adw.NavigationPage page;
Gtk.Window window;

const string[] WORK_FILES = { "arguments", "count", "fail", "request-1", "request-2" };

/* The fake system services. They live on their own thread because polkit is asked synchronously. */

public struct AuthoritySubject {
    public string kind;
    public HashTable<string, Variant> details;
}

public struct AuthorityResult {
    public bool is_authorized;
    public bool is_challenge;
    public HashTable<string, string> details;
}

bool polkit_allows = true;

[DBus (name = "org.freedesktop.PolicyKit1.Authority")]
public class FakePolkit : Object {
    public string backend_name { owned get { return "fake"; } }
    public string backend_version { owned get { return "1"; } }
    public uint backend_features { get { return 0; } }

    public void check_authorization (AuthoritySubject subject, string action_id, HashTable<string, string> details,
                                     uint flags, string cancellation_id, out AuthorityResult result) throws Error {
        result = AuthorityResult () {
            is_authorized = polkit_allows,
            is_challenge = false,
            details = new HashTable<string, string> (str_hash, str_equal)
        };
    }
}

string pretty_name;
string static_name;

[DBus (name = "org.freedesktop.hostname1")]
public class FakeHostname : Object {
    public string hostname { owned get { return static_name; } }
    public string pretty_hostname { owned get { return pretty_name; } }
    public string static_hostname { owned get { return static_name; } }

    public void set_pretty_hostname (string name, bool interactive) throws Error {
        pretty_name = name;
    }

    public void set_static_hostname (string name, bool interactive) throws Error {
        static_name = name;
    }
}

void serve_system_services () {
    var ready = new AsyncQueue<string> ();
    new Thread<bool> ("system-services", () => {
        var context = new MainContext ();
        context.push_thread_default ();
        try {
            var bus = new DBusConnection.for_address_sync (
                Environment.get_variable ("DBUS_SYSTEM_BUS_ADDRESS"),
                DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION
            );
            bus.register_object ("/org/freedesktop/PolicyKit1/Authority", new FakePolkit ());
            bus.register_object ("/org/freedesktop/hostname1", new FakeHostname ());
            foreach (var name in new string[] { "org.freedesktop.PolicyKit1", "org.freedesktop.hostname1" }) {
                bus.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                               "RequestName", new Variant ("(su)", name, 0), null, DBusCallFlags.NONE, -1);
            }
            ready.push ("ready");
            new MainLoop (context).run ();
        } catch (Error e) {
            error (e.message);
        }
        return true;
    });
    ready.pop ();
}

void test_hostnames () {
    assert_cmpstr (Utils.gen_hostname ("Kim's Laptop"), CompareOperator.EQ, "Kims-Laptop");
    assert_cmpstr (Utils.gen_hostname ("  42 is   the answer-2  "), CompareOperator.EQ, "-is-the-answer-2-");
    assert_cmpstr (Utils.gen_hostname ("Zoë"), CompareOperator.EQ, "Zoe");
    assert_cmpstr (Utils.gen_hostname ("123 !!"), CompareOperator.EQ, "-");
    assert_cmpstr (Utils.gen_hostname (""), CompareOperator.EQ, "");
}

string names (Installer.AccountsService.KeyboardLayout[] layouts) {
    var joined = "";
    foreach (unowned var layout in layouts) {
        assert_cmpstr (layout.backend, CompareOperator.EQ, "xkb");
        joined += layout.name + ";";
    }
    return joined;
}

/* A layout that cannot type Latin letters brings the US one along, for the user name and password */
void test_layouts () {
    var german = new InitialSetup.KeyboardLayout ("de", "German");
    assert_false (german.has_variants ());
    assert_cmpstr (german.to_gsd_variant ().print (false), CompareOperator.EQ, "[('xkb', 'de')]");
    assert_cmpstr (names (german.to_accountsservice_array ()), CompareOperator.EQ, "de;");

    var russian = new InitialSetup.KeyboardLayout ("ru", "Russian");
    assert_cmpstr (russian.to_gsd_variant ().print (false), CompareOperator.EQ, "[('xkb', 'us'), ('xkb', 'ru')]");
    assert_cmpstr (names (russian.to_accountsservice_array ()), CompareOperator.EQ, "us;ru;");
    russian.add_variant ("typewriter", "Russian (typewriter)");
    russian.add_variant ("phonetic", "Russian (phonetic)");
    assert_true (russian.has_variants ());

    // "Default" first, then by name
    var variants = russian.get_variants ();
    var first = (InitialSetup.KeyboardVariant) variants.get_item (0);
    var second = (InitialSetup.KeyboardVariant) variants.get_item (1);
    assert_cmpstr (first.display_name, CompareOperator.EQ, "Default");
    assert_cmpstr (second.name, CompareOperator.EQ, "phonetic");
    assert_cmpstr (names (first.to_accountsservice_array ()), CompareOperator.EQ, "us;ru;");
    assert_cmpstr (second.to_gsd_variant ().print (false), CompareOperator.EQ, "[('xkb', 'us'), ('xkb', 'ru+phonetic')]");
    assert_cmpstr (names (second.to_accountsservice_array ()), CompareOperator.EQ, "us;ru+phonetic;");

    german.add_variant ("neo", "German (Neo 2)");
    var neo = (InitialSetup.KeyboardVariant) german.get_variants ().get_item (1);
    assert_cmpstr (neo.to_gsd_variant ().print (false), CompareOperator.EQ, "[('xkb', 'de+neo')]");
    assert_cmpstr (names (neo.to_accountsservice_array ()), CompareOperator.EQ, "de+neo;");
}

void test_locales () {
    var entries = LocaleHelper.get_lang_entries ();
    assert_cmpint (entries["en"].countries.length, CompareOperator.GE, 4);
    assert_cmpint (entries["de"].countries.length, CompareOperator.GE, 2);
    assert_true (entries["de"].countries[0].get_full_code ().has_prefix ("de_"));
    assert_cmpstr (entries["ast"].get_code (), CompareOperator.EQ, "ast");
    assert_cmpstr (LocaleHelper.get_main_country ("en"), CompareOperator.EQ, "US");
    assert_cmpstr (LocaleHelper.get_main_country ("sv"), CompareOperator.EQ, "SE");
    assert_cmpstr (LocaleHelper.get_main_country ("zh"), CompareOperator.EQ, "CN");
    assert_null (LocaleHelper.get_main_country ("eo"));
}

void test_language_page () {
    var view = (Installer.LanguageView) page;
    var steps = 0;
    view.next_step.connect (() => steps++);
    var lists = find_all (view, typeof (Gtk.ListBox));
    var languages = (Gtk.ListBox) lists[0];

    // The preferred languages come first, in their order
    var first = (Installer.LanguageView.LangRow) languages.get_row_at_index (0);
    assert_true (first.preferred_row);
    assert_cmpstr (first.lang_entry.get_code (), CompareOperator.EQ, "en");
    assert_true (first.selected);
    var second = (Installer.LanguageView.LangRow) languages.get_row_at_index (1);
    assert_cmpstr (second.lang_entry.get_code (), CompareOperator.EQ, "zh");

    // Choosing without opening the countries takes the first one
    var select = button (view, "Select");
    select.clicked ();
    assert_cmpint (steps, CompareOperator.EQ, 1);
    assert_true (Configuration.get_default ().lang.has_prefix ("en_"));

    // Activating a language lists its countries with the usual one chosen
    first.activate ();
    var countries = (Gtk.ListBox) find_all (view, typeof (Gtk.ListBox))[1];
    var chosen = (Installer.LanguageView.CountryRow) countries.get_selected_row ();
    assert_cmpstr (chosen.country_entry.alpha_2, CompareOperator.EQ, "US");
    assert_true (chosen.selected);
    button (view, "Select").clicked ();
    assert_cmpstr (Configuration.get_default ().lang, CompareOperator.EQ, "en_US");
    assert_cmpstr (Configuration.get_default ().country, CompareOperator.EQ, "US");
}

/* A right click on "Select" offers to swap the mouse buttons */
void test_left_handed () {
    var view = (Installer.LanguageView) page;
    var select = button (view, "Select");
    var mouse = new Settings ("org.gnome.desktop.peripherals.mouse");
    mouse.set_boolean ("left-handed", false);

    var controllers = select.observe_controllers ();
    Gtk.GestureClick? secondary = null;
    for (uint i = 0; i < controllers.get_n_items (); i++) {
        var click = controllers.get_item (i) as Gtk.GestureClick;
        if (click != null && click.button == Gdk.BUTTON_SECONDARY) {
            secondary = click;
        }
    }
    assert_nonnull (secondary);

    foreach (var expected in new bool[] { true, false }) {
        secondary.pressed (1, 1, 1);
        wait_for (() => message_dialog () != null);
        message_dialog ().response (Gtk.ResponseType.ACCEPT);
        assert_true (mouse.get_boolean ("left-handed") == expected);
        assert_true (Configuration.get_default ().left_handed == expected);
    }

    // Keeping things as they are changes nothing
    secondary.pressed (1, 1, 1);
    wait_for (() => message_dialog () != null);
    message_dialog ().response (Gtk.ResponseType.CANCEL);
    assert_false (mouse.get_boolean ("left-handed"));
}

void test_keyboard_page () {
    unowned var configuration = Configuration.get_default ();
    var view = (KeyboardLayoutView) page;
    var settings = new Settings ("org.gnome.desktop.input-sources");
    var steps = 0;
    view.next_step.connect (() => steps++);
    var layouts = (Gtk.ListBox) find_all (view, typeof (Gtk.ListBox))[0];

    // The layout of the chosen country is preselected
    wait_for (() => {
        var row = layouts.get_selected_row ();
        return row != null && ((Gtk.Label) row.get_child ()).label == "German…";
    });
    var select = button (view, "Select");
    assert_true (select.sensitive);

    // With variants to choose from, the first press shows them and the second goes on
    select.clicked ();
    settle ();
    select.clicked ();
    assert_cmpint (steps, CompareOperator.EQ, 1);
    assert_cmpstr (configuration.keyboard_layout.name, CompareOperator.EQ, "de");
    assert_cmpstr (settings.get_value ("sources").print (false), CompareOperator.EQ, "[('xkb', 'de')]");

    var variants = (Gtk.ListBox) find_all (view, typeof (Gtk.ListBox))[1];
    variants.select_row (variants.get_row_at_index (1));
    var name = configuration.keyboard_variant.name;
    assert_cmpstr (settings.get_value ("sources").print (false), CompareOperator.EQ, "[('xkb', 'de+%s')]".printf (name));
}

void test_network_page () {
    var view = (Installer.NetworkView) page;
    var steps = 0;
    view.next_step.connect (() => steps++);
    button (view, "Skip").clicked ();
    assert_cmpint (steps, CompareOperator.EQ, 1);

    // Coming online moves on by itself, once
    var monitor = NetworkMonitor.get_default ();
    assert_true (monitor.get_network_available ());
    monitor.network_changed (true);
    monitor.network_changed (true);
    assert_cmpint (steps, CompareOperator.EQ, 2);
    assert_nonnull (button (view, "Next"));
}

void test_secure_boot_page () {
    var view = (Installer.NvidiaView) page;
    var steps = 0;
    view.next_step.connect (() => steps++);
    assert_true (has_text (view, "universalblue"));
    assert_true (has_text (view, "Enroll MOK"));
    button (view, "Next").clicked ();
    assert_cmpint (steps, CompareOperator.EQ, 1);
}

void test_account_form () {
    var view = (Installer.AccountView) page;
    var name = field (view, "Full Name");
    var username = (Granite.ValidatedEntry) field (view, "Username");
    var password = field (view, "Choose a Password");
    var confirm = field (view, "Confirm Password");
    var device = field (view, "Device name");
    var finish = button (view, "Finish Setup");
    wait_for (() => device.sensitive);
    assert_cmpstr (device.text, CompareOperator.EQ, "Kim’s Laptop");
    assert_false (finish.sensitive);
    assert_false (confirm.sensitive);

    name.text = "Zoë de la 2nd-Cruz!";
    assert_cmpstr (username.text, CompareOperator.EQ, "zoedela2nd-cruz");
    assert_true (username.is_valid);

    username.text = "Has Space";
    assert_false (username.is_valid);
    assert_true (has_text (view, "A username must only contain"));
    username.text = "root";
    assert_false (username.is_valid);
    assert_true (has_text (view, "already taken"));
    username.text = "";
    assert_false (username.is_valid);
    username.text = "kimexample";

    password.text = "a";
    assert_true (confirm.sensitive);
    var strength = (Gtk.LevelBar) find_all (view, typeof (Gtk.LevelBar))[0];
    assert_cmpfloat (strength.value, CompareOperator.EQ, 0);
    password.text = "tangled-Orbit-93-quartz";
    // The bar shows libpwquality's own score (nothing where it cannot judge, as without its dictionary)
    void* problem;
    var score = new PasswordQuality.Settings ().check (password.text, null, null, out problem);
    assert_cmpfloat (strength.value, CompareOperator.EQ, int.max (score, 0));
    confirm.text = "tangled";
    assert_true (has_text (view, "Passwords do not match"));
    assert_false (finish.sensitive);
    confirm.text = password.text;
    assert_true (finish.sensitive);
    assert_true (window.default_widget == finish);

    device.text = "!!!";
    assert_false (finish.sensitive);
    device.text = "Den PC";
    assert_true (finish.sensitive);

    password.text = "";
    assert_cmpstr (confirm.text, CompareOperator.EQ, "");
    assert_false (confirm.sensitive);
    assert_false (finish.sensitive);
}

string slurp (string name) {
    string contents = "";
    try {
        FileUtils.get_contents (Path.build_filename (work_dir, name), out contents);
    } catch (Error e) {
        return "";
    }
    return contents;
}

Json.Object request (int number) {
    var parser = new Json.Parser ();
    try {
        parser.load_from_data (slurp ("request-%d".printf (number)));
    } catch (Error e) {
        error (e.message);
    }
    return parser.get_root ().dup_object ();
}

void test_create_account () {
    Configuration.get_default ().left_handed = true;

    var view = (Installer.AccountView) page;
    button (view, "Finish Setup").clicked ();

    // The first try finds no way to encrypt: nothing goes on without being asked
    wait_for (() => message_dialog () != null);
    assert_true (has_text (message_dialog (), "can’t be encrypted"));
    assert_cmpstr (pretty_name, CompareOperator.EQ, "Den PC");
    assert_cmpstr (static_name, CompareOperator.EQ, "Den-PC");
    var first = request (1);
    assert_cmpstr (first.get_string_member ("userName"), CompareOperator.EQ, "kimexample");
    assert_cmpstr (first.get_string_member ("realName"), CompareOperator.EQ, "Kim Example");
    assert_cmpstr (first.get_string_member ("password"), CompareOperator.EQ, "tangled-Orbit-93-quartz");
    assert_cmpstr (first.get_array_member ("keyboardLayouts").get_string_element (1), CompareOperator.EQ, "ru");
    assert_true (first.get_boolean_member ("leftHanded"));
    assert_false (first.get_boolean_member ("allowUnencrypted"));
    // The password travels on standard input only
    assert_cmpstr (slurp ("arguments").strip (), CompareOperator.EQ, "/usr/libexec/oculus-initial-setup-apply");

    var finish = button (view, "Finish Setup");
    var content = field (view, "Full Name");
    assert_false (content.is_sensitive ());
    message_dialog ().response (Gtk.ResponseType.ACCEPT);
    wait_for (() => content.is_sensitive ());
    assert_true (request (2).get_boolean_member ("allowUnencrypted"));
    assert_null (message_dialog ());
    assert_false (finish.sensitive);
}

void test_create_account_failures () {
    var view = (Installer.AccountView) page;

    // Going back from the warning creates nothing more
    FileUtils.unlink (Path.build_filename (work_dir, "count"));
    button (view, "Finish Setup").clicked ();
    wait_for (() => message_dialog () != null);
    message_dialog ().response (Gtk.ResponseType.CANCEL);
    var name = field (view, "Full Name");
    wait_for (() => name.is_sensitive ());
    assert_cmpstr (slurp ("count").strip (), CompareOperator.EQ, "1");

    // Any other failure is shown with the helper's words
    try {
        FileUtils.set_contents (Path.build_filename (work_dir, "fail"), "");
    } catch (Error e) {
        error (e.message);
    }
    field (view, "Device name").text = "Den PC 2";
    button (view, "Finish Setup").clicked ();
    wait_for (() => message_dialog () != null);
    assert_true (has_text (message_dialog (), "Creating an account for “kimexample” failed"));
    message_dialog ().response (Gtk.ResponseType.CLOSE);
    FileUtils.unlink (Path.build_filename (work_dir, "fail"));

    // Without permission to name the device, no account is made
    polkit_allows = false;
    FileUtils.unlink (Path.build_filename (work_dir, "count"));
    field (view, "Device name").text = "Den PC 3";
    button (view, "Finish Setup").clicked ();
    wait_for (() => message_dialog () != null);
    assert_true (has_text (message_dialog (), "Couldn't get permission"));
    assert_cmpstr (slurp ("count"), CompareOperator.EQ, "");
    message_dialog ().response (Gtk.ResponseType.CLOSE);
    polkit_allows = true;
}

/* Each case starts with nothing chosen, the settings and services as at first and no earlier run of the helper */
void reset () {
    var configuration = Configuration.get_default ();
    configuration.lang = null;
    configuration.country = null;
    configuration.keyboard_layout = null;
    configuration.keyboard_variant = null;
    configuration.left_handed = false;
    new Settings ("org.gnome.desktop.peripherals.mouse").reset ("left-handed");
    new Settings ("org.gnome.desktop.input-sources").reset ("sources");
    polkit_allows = true;
    pretty_name = "Kim’s Laptop";
    static_name = "kims-laptop";
    foreach (unowned var file in WORK_FILES) {
        FileUtils.unlink (Path.build_filename (work_dir, file));
    }
}

void open_page (Adw.NavigationPage made) {
    page = made;
    window = show (page);
}

void set_up_language (void* fixture) {
    reset ();
    open_page (new Installer.LanguageView ());
}

void set_up_keyboard (void* fixture) {
    reset ();
    Configuration.get_default ().country = "DE";
    open_page (new KeyboardLayoutView ());
}

void set_up_network (void* fixture) {
    reset ();
    open_page (new Installer.NetworkView ());
}

void set_up_secure_boot (void* fixture) {
    reset ();
    open_page (new Installer.NvidiaView ());
}

void set_up_account (void* fixture) {
    reset ();
    open_page (new Installer.AccountView ());
}

void set_up_filled_account (void* fixture) {
    set_up_account (fixture);
    // Chosen on the pages before this one
    unowned var configuration = Configuration.get_default ();
    configuration.lang = "de_DE";
    configuration.keyboard_layout = new InitialSetup.KeyboardLayout ("ru", "Russian");
    var device = field (page, "Device name");
    wait_for (() => device.sensitive);
    field (page, "Full Name").text = "Kim Example";
    field (page, "Choose a Password").text = "tangled-Orbit-93-quartz";
    field (page, "Confirm Password").text = "tangled-Orbit-93-quartz";
    device.text = "Den PC";
}

void tear_down (void* fixture) {
    var toplevels = Gtk.Window.list_toplevels ();
    foreach (unowned var toplevel in toplevels) {
        ((Gtk.Window) toplevel).destroy ();
    }
    window = null;
    page = null;
    reset ();
}

public int main (string[] args) {
    try {
        work_dir = DirUtils.make_tmp ("setup-test-XXXXXX");
        // Refuses the first request as the real helper does when it cannot encrypt
        var script = """#!/bin/sh
cd "%s"
echo "$@" > arguments
n=$(( $(cat count 2>/dev/null || echo 0) + 1 ))
echo $n > count
cat > request-$n
if [ -e fail ]; then echo "homectl said no"; exit 1; fi
[ $n = 1 ] && exit 3
exit 0
""".printf (work_dir);
        var pkexec = Path.build_filename (work_dir, "pkexec");
        FileUtils.set_contents (pkexec, script);
        FileUtils.chmod (pkexec, 0755);
    } catch (Error e) {
        error (e.message);
    }
    Environment.set_variable ("PATH", work_dir + ":" + Environment.get_variable ("PATH"), true);
    Environment.set_variable ("HOME", work_dir, true);
    Environment.set_variable ("GSETTINGS_BACKEND", "memory", true);
    Environment.set_variable ("GIO_USE_NETWORK_MONITOR", "base", true);
    Environment.set_variable ("GDK_DEBUG", "no-portals", true);
    Environment.set_variable ("ADW_DISABLE_PORTAL", "1", true);
    if (Environment.find_program_in_path ("dbus-daemon") == null) {
        return 77;
    }
    // A bus of the test's own, up before GTK. It forgets the display, so keep that
    var x11 = Environment.get_variable ("DISPLAY");
    var wayland = Environment.get_variable ("WAYLAND_DISPLAY");
    var test_bus = new TestDBus (TestDBusFlags.NONE);
    test_bus.add_service_dir ("/usr/share/dbus-1/services"); // as any session bus has
    test_bus.up ();
    // Stand-ins only: the machine's own services are never asked
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", test_bus.get_bus_address (), true);
    if (x11 != null) {
        Environment.set_variable ("DISPLAY", x11, true);
    }
    if (wayland != null) {
        Environment.set_variable ("WAYLAND_DISPLAY", wayland, true);
    }

    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    if (!Gtk.init_check ()) {
        test_bus.stop ();
        return 77;
    }
    Adw.init ();
    Granite.init ();
    serve_system_services ();

    // The account page quits the application when it is done
    var application = new Application (null, ApplicationFlags.NON_UNIQUE);
    try {
        application.register ();
    } catch (Error e) {
        error (e.message);
    }

    Test.add_func ("/utils/hostname", test_hostnames);
    Test.add_func ("/keyboard/layouts", test_layouts);
    Test.add_func ("/locale/languages", test_locales);
    var views = new TestSuite ("views");
    views.add (new TestCase ("language", set_up_language, (fixture) => test_language_page (), tear_down));
    views.add (new TestCase ("left-handed", set_up_language, (fixture) => test_left_handed (), tear_down));
    views.add (new TestCase ("keyboard", set_up_keyboard, (fixture) => test_keyboard_page (), tear_down));
    views.add (new TestCase ("network", set_up_network, (fixture) => test_network_page (), tear_down));
    views.add (new TestCase ("secure-boot", set_up_secure_boot, (fixture) => test_secure_boot_page (), tear_down));
    TestSuite.get_root ().add_suite ((owned) views);
    var account = new TestSuite ("account");
    account.add (new TestCase ("form", set_up_account, (fixture) => test_account_form (), tear_down));
    account.add (new TestCase ("create", set_up_filled_account, (fixture) => test_create_account (), tear_down));
    account.add (new TestCase ("failures", set_up_filled_account, (fixture) => test_create_account_failures (),
                               tear_down));
    TestSuite.get_root ().add_suite ((owned) account);
    var result = Test.run ();

    // The private bus goes away with the test: that must not end it first
    try {
        Bus.get_sync (BusType.SESSION).exit_on_close = false;
        Bus.get_sync (BusType.SYSTEM).exit_on_close = false;
    } catch (IOError e) {
        error (e.message);
    }
    test_bus.stop ();
    FileUtils.unlink (Path.build_filename (work_dir, "pkexec"));
    DirUtils.remove (work_dir);
    return result;
}
