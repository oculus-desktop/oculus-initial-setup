[DBus (name = "io.elementary.SettingsDaemon.AccountsService")]
public interface Installer.AccountsService : Object {
    public struct KeyboardLayout {
        public string backend;
        public string name;
    }

    public abstract KeyboardLayout[] keyboard_layouts { owned get; set; }
    public abstract uint active_keyboard_layout { get; set; }
    public abstract bool left_handed { get; set; }
}
