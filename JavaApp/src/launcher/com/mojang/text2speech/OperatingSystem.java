package com.mojang.text2speech;

public enum OperatingSystem {
    LINUX("linux"),
    WINDOWS("win"),
    MAC_OS("mac"),
    UNSUPPORTED("");

    private final String detectWith;

    OperatingSystem(final String detectWith) {
        this.detectWith = detectWith;
    }

    public static OperatingSystem get() {
        final String name = System.getProperty("os.name", "").toLowerCase();
        if (name.contains("linux")) {
            return LINUX;
        }
        if (name.contains("win")) {
            return WINDOWS;
        }
        if (name.contains("mac")) {
            return MAC_OS;
        }
        return UNSUPPORTED;
    }
}
