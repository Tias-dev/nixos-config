{
  name,
  class,
  bundles,
  modules,
}: let
  existsInClass = modules ? ${class} && modules.${class} ? ${name};
in
  if bundles ? ${name}
  then
    # Expand a bundle into leaf names. Bundle entries are looked up only in the
    # class registry, so a name that is both a bundle and a leaf (e.g.
    # "desktop") refers to the leaf inside the bundle. This also prevents
    # nesting bundles inside bundles (§4.2 of docs/modules-design.md).
    map
    (leaf:
      if modules ? ${class} && modules.${class} ? ${leaf}
      then leaf
      else throw "Bundle '${name}' references unknown ${class} module '${leaf}'!")
    bundles.${name}.${class} or [] # bundle doesn't cover this class -> skip
  else if existsInClass
  then [name]
  else throw "Name '${name}' doesn't exist in bundles or in '${class}' modules!"
