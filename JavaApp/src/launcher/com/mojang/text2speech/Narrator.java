package com.mojang.text2speech;

public interface Narrator {
    Narrator EMPTY = new NarratorDummy();

    void say(final String msg, final boolean interrupt);

    void say(final String msg, final boolean interrupt, final float volume);

    void clear();

    boolean active();

    void destroy();

    class InitializeException extends Exception {
        public InitializeException(final String message) {
            super(message);
        }

        public InitializeException(final String message, final Throwable cause) {
            super(message, cause);
        }
    }

    class FatalException extends RuntimeException {
        public FatalException(final String message) {
            super(message);
        }
    }

    static Narrator getNarrator() {
        return new NarratorDummy();
    }

    static void setJNAPath(String sep) {
        System.setProperty("jna.library.path", System.getProperty("jna.library.path") + sep + "./src/natives/resources/");
        System.setProperty("jna.library.path", System.getProperty("jna.library.path") + sep + System.getProperty("java.library.path"));
    }
}
