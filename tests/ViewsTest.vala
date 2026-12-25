/* The setup pages driven as a person would, with stand-ins for hostnamed, polkit and pkexec */

delegate bool Condition ();

void wait_for (owned Condition done) {
    var until = get_monotonic_time () + 10 * TimeSpan.SECOND;
    while (!done ()) {
        assert (get_monotonic_time () < until);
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
    assert (Utils.gen_hostname ("Kim's Laptop") == "Kims-Laptop");
    assert (Utils.gen_hostname ("  42 is   the answer-2  ") == "-is-the-answer-2-");
    assert (Utils.gen_hostname ("Zoë") == "Zoe");
    assert (Utils.gen_hostname ("123 !!") == "-");
    assert (Utils.gen_hostname ("") == "");
}

string names (Installer.AccountsService.KeyboardLayout[] layouts) {
    var joined = "";
    foreach (unowned var layout in layouts) {
        assert (layout.backend == "xkb");
        joined += layout.name + ";";
    }
    return joined;
}

/* A layout that cannot type Latin letters brings the US one along, for the user name and password */
void test_layouts () {
    var german = new InitialSetup.KeyboardLayout ("de", "German");
    assert (!german.has_variants ());
    assert (german.to_gsd_variant ().print (false) == "[('xkb', 'de')]");
    assert (names (german.to_accountsservice_array ()) == "de;");

    var russian = new InitialSetup.KeyboardLayout ("ru", "Russian");
    assert (russian.to_gsd_variant ().print (false) == "[('xkb', 'us'), ('xkb', 'ru')]");
    assert (names (russian.to_accountsservice_array ()) == "us;ru;");
    russian.add_variant ("typewriter", "Russian (typewriter)");
    russian.add_variant ("phonetic", "Russian (phonetic)");
    assert (russian.has_variants ());

    // "Default" first, then by name
    var variants = russian.get_variants ();
    var first = (InitialSetup.KeyboardVariant) variants.get_item (0);
    var second = (InitialSetup.KeyboardVariant) variants.get_item (1);
    assert (first.display_name == "Default" && second.name == "phonetic");
    assert (names (first.to_accountsservice_array ()) == "us;ru;");
    assert (second.to_gsd_variant ().print (false) == "[('xkb', 'us'), ('xkb', 'ru+phonetic')]");
    assert (names (second.to_accountsservice_array ()) == "us;ru+phonetic;");

    german.add_variant ("neo", "German (Neo 2)");
    var neo = (InitialSetup.KeyboardVariant) german.get_variants ().get_item (1);
    assert (neo.to_gsd_variant ().print (false) == "[('xkb', 'de+neo')]");
    assert (names (neo.to_accountsservice_array ()) == "de+neo;");
}

void test_locales () {
    var entries = LocaleHelper.get_lang_entries ();
    assert (entries["en"].countries.length >= 4);
    assert (entries["de"].countries.length >= 2);
    assert (entries["de"].countries[0].get_full_code ().has_prefix ("de_"));
    assert (entries["ast"].get_code () == "ast");
    assert (LocaleHelper.get_main_country ("en") == "US");
    assert (LocaleHelper.get_main_country ("sv") == "SE");
    assert (LocaleHelper.get_main_country ("zh") == "CN");
    assert (LocaleHelper.get_main_country ("eo") == null);
}

void test_language_page () {
    var view = new Installer.LanguageView ();
    var window = show (view);
    var steps = 0;
    view.next_step.connect (() => steps++);
    var lists = find_all (view, typeof (Gtk.ListBox));
    var languages = (Gtk.ListBox) lists[0];

    // The preferred languages come first, in their order
    var first = (Installer.LanguageView.LangRow) languages.get_row_at_index (0);
    assert (first.preferred_row && first.lang_entry.get_code () == "en" && first.selected);
    var second = (Installer.LanguageView.LangRow) languages.get_row_at_index (1);
    assert (second.lang_entry.get_code () == "zh");

    // Choosing without opening the countries takes the first one
    var select = button (view, "Select");
    select.clicked ();
    assert (steps == 1);
    assert (Configuration.get_default ().lang.has_prefix ("en_"));

    // Activating a language lists its countries with the usual one chosen
    first.activate ();
    var countries = (Gtk.ListBox) find_all (view, typeof (Gtk.ListBox))[1];
    var chosen = (Installer.LanguageView.CountryRow) countries.get_selected_row ();
    assert (chosen.country_entry.alpha_2 == "US" && chosen.selected);
    button (view, "Select").clicked ();
    assert (Configuration.get_default ().lang == "en_US");
    assert (Configuration.get_default ().country == "US");
    window.destroy ();
}

/* A right click on "Select" offers to swap the mouse buttons */
void test_left_handed () {
    var view = new Installer.LanguageView ();
    var window = show (view);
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
    assert (secondary != null);

    foreach (var expected in new bool[] { true, false }) {
        secondary.pressed (1, 1, 1);
        wait_for (() => message_dialog () != null);
        message_dialog ().response (Gtk.ResponseType.ACCEPT);
        assert (mouse.get_boolean ("left-handed") == expected);
        assert (Configuration.get_default ().left_handed == expected);
    }

    // Keeping things as they are changes nothing
    secondary.pressed (1, 1, 1);
    wait_for (() => message_dialog () != null);
    message_dialog ().response (Gtk.ResponseType.CANCEL);
    assert (!mouse.get_boolean ("left-handed"));
    window.destroy ();
}

void test_keyboard_page () {
    unowned var configuration = Configuration.get_default ();
    configuration.country = "DE";
    var view = new KeyboardLayoutView ();
    var window = show (view);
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
    assert (select.sensitive);

    // With variants to choose from, the first press shows them and the second goes on
    select.clicked ();
    settle ();
    select.clicked ();
    assert (steps == 1);
    assert (configuration.keyboard_layout.name == "de");
    assert (settings.get_value ("sources").print (false) == "[('xkb', 'de')]");

    var variants = (Gtk.ListBox) find_all (view, typeof (Gtk.ListBox))[1];
    variants.select_row (variants.get_row_at_index (1));
    var name = configuration.keyboard_variant.name;
    assert (settings.get_value ("sources").print (false) == "[('xkb', 'de+%s')]".printf (name));
    window.destroy ();
}

void test_network_page () {
    var view = new Installer.NetworkView ();
    var window = show (view);
    var steps = 0;
    view.next_step.connect (() => steps++);
    button (view, "Skip").clicked ();
    assert (steps == 1);

    // Coming online moves on by itself, once
    var monitor = NetworkMonitor.get_default ();
    assert (monitor.get_network_available ());
    monitor.network_changed (true);
    monitor.network_changed (true);
    assert (steps == 2);
    assert (button (view, "Next") != null);
    window.destroy ();
}

void test_secure_boot_page () {
    // The page is only shown when the status file exists; without one, as here, building it logs criticals
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR);
    var view = new Installer.NvidiaView ();
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    var window = show (view);
    var steps = 0;
    view.next_step.connect (() => steps++);
    assert (has_text (view, "universalblue"));
    assert (has_text (view, "Enroll MOK"));
    button (view, "Next").clicked ();
    assert (steps == 1);
    window.destroy ();
}

void test_account_form () {
    var view = new Installer.AccountView ();
    var window = show (view);
    var name = field (view, "Full Name");
    var username = (Granite.ValidatedEntry) field (view, "Username");
    var password = field (view, "Choose a Password");
    var confirm = field (view, "Confirm Password");
    var device = field (view, "Device name");
    var finish = button (view, "Finish Setup");
    wait_for (() => device.sensitive);
    assert (device.text == "Kim’s Laptop");
    assert (!finish.sensitive && !confirm.sensitive);

    name.text = "Zoë de la 2nd-Cruz!";
    assert (username.text == "zoedela2nd-cruz");
    assert (username.is_valid);

    username.text = "Has Space";
    assert (!username.is_valid && has_text (view, "A username must only contain"));
    username.text = "root";
    assert (!username.is_valid && has_text (view, "already taken"));
    username.text = "";
    assert (!username.is_valid);
    username.text = "kimexample";

    password.text = "a";
    assert (confirm.sensitive);
    var strength = (Gtk.LevelBar) find_all (view, typeof (Gtk.LevelBar))[0];
    assert (strength.value == 0);
    password.text = "tangled-Orbit-93-quartz";
    // The bar shows libpwquality's own score (nothing where it cannot judge, as without its dictionary)
    void* problem;
    var score = new PasswordQuality.Settings ().check (password.text, null, null, out problem);
    assert (strength.value == int.max (score, 0));
    confirm.text = "tangled";
    assert (has_text (view, "Passwords do not match") && !finish.sensitive);
    confirm.text = password.text;
    assert (finish.sensitive && window.default_widget == finish);

    device.text = "!!!";
    assert (!finish.sensitive);
    device.text = "Den PC";
    assert (finish.sensitive);

    password.text = "";
    assert (confirm.text == "" && !confirm.sensitive && !finish.sensitive);
    window.destroy ();
}

string work_dir;

Installer.AccountView filled_account (out Gtk.Window window) {
    var view = new Installer.AccountView ();
    window = show (view);
    var device = field (view, "Device name");
    wait_for (() => device.sensitive);
    field (view, "Full Name").text = "Kim Example";
    field (view, "Choose a Password").text = "tangled-Orbit-93-quartz";
    field (view, "Confirm Password").text = "tangled-Orbit-93-quartz";
    device.text = "Den PC";
    return view;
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
    var configuration = Configuration.get_default ();
    configuration.lang = "de_DE";
    configuration.keyboard_layout = new InitialSetup.KeyboardLayout ("ru", "Russian");
    configuration.keyboard_variant = null;
    configuration.left_handed = true;

    Gtk.Window window;
    var view = filled_account (out window);
    button (view, "Finish Setup").clicked ();

    // The first try finds no way to encrypt: nothing goes on without being asked
    wait_for (() => message_dialog () != null);
    assert (has_text (message_dialog (), "can’t be encrypted"));
    assert (pretty_name == "Den PC" && static_name == "Den-PC");
    var first = request (1);
    assert (first.get_string_member ("userName") == "kimexample");
    assert (first.get_string_member ("realName") == "Kim Example");
    assert (first.get_string_member ("password") == "tangled-Orbit-93-quartz");
    assert (first.get_array_member ("keyboardLayouts").get_string_element (1) == "ru");
    assert (first.get_boolean_member ("leftHanded"));
    assert (!first.get_boolean_member ("allowUnencrypted"));
    // The password travels on standard input only
    assert (slurp ("arguments").strip () == "/usr/libexec/oculus-initial-setup-apply");

    var finish = button (view, "Finish Setup");
    var content = field (view, "Full Name");
    assert (!content.is_sensitive ());
    message_dialog ().response (Gtk.ResponseType.ACCEPT);
    wait_for (() => content.is_sensitive ());
    assert (request (2).get_boolean_member ("allowUnencrypted"));
    assert (message_dialog () == null && !finish.sensitive);
    window.destroy ();
}

void test_create_account_failures () {
    Gtk.Window window;
    var view = filled_account (out window);

    // Going back from the warning creates nothing more
    FileUtils.unlink (Path.build_filename (work_dir, "count"));
    button (view, "Finish Setup").clicked ();
    wait_for (() => message_dialog () != null);
    message_dialog ().response (Gtk.ResponseType.CANCEL);
    var name = field (view, "Full Name");
    wait_for (() => name.is_sensitive ());
    assert (slurp ("count").strip () == "1");

    // Any other failure is shown with the helper's words
    try {
        FileUtils.set_contents (Path.build_filename (work_dir, "fail"), "");
    } catch (Error e) {
        error (e.message);
    }
    field (view, "Device name").text = "Den PC 2";
    button (view, "Finish Setup").clicked ();
    wait_for (() => message_dialog () != null);
    assert (has_text (message_dialog (), "Creating an account for “kimexample” failed"));
    message_dialog ().response (Gtk.ResponseType.CLOSE);
    FileUtils.unlink (Path.build_filename (work_dir, "fail"));

    // Without permission to name the device, no account is made
    polkit_allows = false;
    FileUtils.unlink (Path.build_filename (work_dir, "count"));
    field (view, "Device name").text = "Den PC 3";
    button (view, "Finish Setup").clicked ();
    wait_for (() => message_dialog () != null);
    assert (has_text (message_dialog (), "Couldn't get permission"));
    assert (slurp ("count") == "");
    message_dialog ().response (Gtk.ResponseType.CLOSE);
    polkit_allows = true;
    window.destroy ();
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
    var session = Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS");
    if (session == null) {
        return 77;
    }
    // Stand-ins only: the machine's own services are never asked
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", session, true);

    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    if (!Gtk.init_check ()) {
        return 77;
    }
    Adw.init ();
    Granite.init ();
    pretty_name = "Kim’s Laptop";
    static_name = "kims-laptop";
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
    Test.add_func ("/views/language", test_language_page);
    Test.add_func ("/views/left-handed", test_left_handed);
    Test.add_func ("/views/keyboard", test_keyboard_page);
    Test.add_func ("/views/network", test_network_page);
    Test.add_func ("/views/secure-boot", test_secure_boot_page);
    Test.add_func ("/account/form", test_account_form);
    Test.add_func ("/account/create", test_create_account);
    Test.add_func ("/account/failures", test_create_account_failures);
    var result = Test.run ();

    foreach (var file in new string[] { "pkexec", "arguments", "count", "request-1", "request-2" }) {
        FileUtils.unlink (Path.build_filename (work_dir, file));
    }
    DirUtils.remove (work_dir);
    return result;
}
