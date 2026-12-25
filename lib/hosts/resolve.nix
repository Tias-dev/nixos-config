{
  name,
  class,
  bundles,
  modules,
}:
if bundles ? ${name}
then bundles.${name}.${class} or [] # bundle don't cover this class -> skip
else if modules ? ${class} && modules.${class} ? ${name}
then [modules.${class}.${name}]
else throw "Name '${name}' doesn't exist in bundles or in '${class}' modules!"
