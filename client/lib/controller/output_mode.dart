/// Output modes (Z-06): 1 speaks immediately, 2 shows the text first
/// (default), 3 is text-only. Stored in the settings store by `name`.
enum OutputMode { direct, review, displayOnly }

OutputMode outputModeFromName(String? name) =>
    OutputMode.values.where((m) => m.name == name).firstOrNull ?? OutputMode.review;
