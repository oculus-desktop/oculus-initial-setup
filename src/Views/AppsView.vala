/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * Shown after "Finish Setup" while the default apps are still downloading. The download is done by the system service
 * oculus-flatpak-preinstall (see oculus-desktop/os-image), which reports here through a status file. Setup can always
 * be finished when the download fails or does not move: the service keeps retrying after login.
 */
public class Installer.AppsView : AbstractInstallerView {
    private const string STATUS_PATH = "/run/oculus-preinstall/status.json";
    private const int POLL_MILLISECONDS = 500;
    // Offer to go on without the apps when nothing has happened for this long
    private const int STALL_SECONDS = 60;

    private Gtk.ProgressBar progress_bar;
    private Gtk.Label status_label;
    private Gtk.Button continue_button;
    private uint poll_id = 0;

    // Whether there is anything to wait for: the service is on this system, has not finished and can reach the network
    public static bool needed () {
        if (!NetworkMonitor.get_default ().get_network_available ()) {
            return false;
        }

        string state;
        double fraction;
        return read_status (out state, out fraction) && state != "done";
    }

    construct {
        var image = new Gtk.Image.from_icon_name ("system-software-install") {
            pixel_size = 128,
            valign = Gtk.Align.END
        };

        title = _("Downloading Apps");
        can_pop = false;

        var title_label = new Gtk.Label (title);

        var details_label = new Gtk.Label (_("Setup finishes by itself when your apps are ready")) {
            hexpand = true,
            max_width_chars = 1, // Make Gtk wrap, but not expand the window
            wrap = true,
            xalign = 0
        };
        details_label.add_css_class (Granite.STYLE_CLASS_H3_LABEL);

        progress_bar = new Gtk.ProgressBar () {
            show_text = true
        };

        status_label = new Gtk.Label ("") {
            max_width_chars = 1,
            wrap = true,
            xalign = 0
        };

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12) {
            valign = Gtk.Align.CENTER,
            vexpand = true
        };
        box.append (details_label);
        box.append (progress_bar);
        box.append (status_label);

        title_area.append (image);
        title_area.append (title_label);
        content_area.append (box);

        continue_button = new Gtk.Button.with_label (_("Continue Without Waiting")) {
            visible = false
        };
        action_area.append (continue_button);
    }

    // Returns when the apps are installed, or when the user chooses to go on without them
    public async void wait_for_apps () {
        var last_change = get_monotonic_time ();
        var last_state = "";
        var last_fraction = -1.0;

        var handler = continue_button.clicked.connect (() => {
            Source.remove (poll_id);
            poll_id = 0;
            wait_for_apps.callback ();
        });

        poll_id = Timeout.add (POLL_MILLISECONDS, () => {
            string state;
            double fraction;
            if (!read_status (out state, out fraction)) {
                state = "waiting";
                fraction = 0;
            }

            if (state != last_state || fraction != last_fraction) {
                last_state = state;
                last_fraction = fraction;
                last_change = get_monotonic_time ();
                show_status (state, fraction);
            }

            continue_button.visible = state == "failed"
                || get_monotonic_time () - last_change > STALL_SECONDS * TimeSpan.SECOND;

            if (state == "done") {
                poll_id = 0;
                wait_for_apps.callback ();
                return Source.REMOVE;
            }

            return Source.CONTINUE;
        });

        yield;
        continue_button.disconnect (handler);
    }

    private void show_status (string state, double fraction) {
        switch (state) {
            case "installing":
                progress_bar.fraction = fraction;
                status_label.label = "";
                break;
            case "failed":
                progress_bar.fraction = 0;
                status_label.label = _("The download didn’t finish. It will be tried again, and you can continue now: your apps will appear once it succeeds.");
                announce (status_label.label, MEDIUM);
                break;
            default:
                progress_bar.pulse ();
                status_label.label = _("Preparing…");
                break;
        }
    }

    // False when there is no status file: not an Oculus image, or the service has not started
    private static bool read_status (out string state, out double fraction) {
        state = "";
        fraction = 0;

        try {
            var parser = new Json.Parser ();
            parser.load_from_file (STATUS_PATH);
            var status = parser.get_root ().get_object ();
            state = status.get_string_member ("state");
            fraction = status.get_double_member ("fraction").clamp (0, 1);
            return true;
        } catch (Error e) {
            debug ("No app download status: %s", e.message);
            return false;
        }
    }
}
