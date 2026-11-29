[CCode (cheader_filename = "webp_anim.h")]
namespace IrisWebp {
    [Compact]
    [CCode (cname = "IrisWebpAnim", free_function = "iris_webp_anim_free")]
    public class Anim {
        [CCode (cname = "iris_webp_anim_new_from_file")]
        public static Anim? from_file (string path);

        [CCode (cname = "iris_webp_anim_get_width")]
        public int get_width ();

        [CCode (cname = "iris_webp_anim_get_height")]
        public int get_height ();

        [CCode (cname = "iris_webp_anim_get_frame_count")]
        public uint32 get_frame_count ();

        [CCode (cname = "iris_webp_anim_next_frame")]
        public GLib.Bytes? next_frame (out int duration_ms);
    }
}
