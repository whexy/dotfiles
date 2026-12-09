# wetype-dictate

Dictation for fcitx5 on Linux, as WeType for macOS does it on the right Option
key. `dotfiles.keyboard.dictation` turns it on (the `gui` cap does on Linux).

## Use

Tap the right Super key (the Option/Start key beside the right Fn) to start
listening. The text appears as underlined preedit in the focused field while
you speak. Tap again to replace it with the polished transcript, or press
Escape to drop it.

Held with another key, right Super stays Super, so niri's shortcuts keep
working.

## Settings

Fcitx 5 Configuration → Addons → WeType Dictation: the streaming engine,
polish and its model, and a glossary of terms whose spelling to keep. fcitx5
saves them in `~/.config/fcitx5/conf/wetypedictate.conf`, which Home Manager
leaves alone.
