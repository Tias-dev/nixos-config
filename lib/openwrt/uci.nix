{lib}: let
  inherit (lib) concatMapStrings concatMapStringsSep optionalString;

  scalarToString = value:
    if builtins.isBool value
    then
      (
        if value
        then "1"
        else "0"
      )
    else toString value;

  # UCI values are single-quoted shell words. A literal single quote is
  # written as '\'' (close quote, escaped quote, reopen quote).
  quote = value: "'${lib.replaceStrings ["'"] ["'\\''"] (scalarToString value)}'";

  # UCI only accepts letters, digits and underscores in a section name. A
  # single invalid character (e.g. the hyphen in `allow-dhcp-renew`) makes
  # `uci` abort the parse of the whole file, silently dropping every section
  # after it. Names are cosmetic, so map anything else to an underscore.
  sectionName = name:
    lib.stringAsChars (char:
      if builtins.match "[A-Za-z0-9_]" char != null
      then char
      else "_")
    name;

  renderSection = section:
    "config ${section.type}${optionalString (section.name != null) " ${quote (sectionName section.name)}"}\n"
    + concatMapStrings (name: "\toption ${name} ${quote section.options.${name}}\n") (builtins.attrNames section.options)
    + concatMapStrings (
      name:
        concatMapStrings (value: "\tlist ${name} ${quote value}\n") section.lists.${name}
    )
    (builtins.attrNames section.lists);
in
  sections: concatMapStringsSep "\n" renderSection sections
