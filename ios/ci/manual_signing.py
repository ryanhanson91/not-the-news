# Apply manual distribution signing only to the NotTheNews app target, only on the CI runner.
# Command-line signing overrides apply to Swift package targets too, and RevenueCat doesn't support them.
import json, os, re

p = "NotTheNews.xcodeproj/project.pbxproj"
s = open(p).read()
profile = os.environ["PROFILE_NAME"]
team = os.environ.get("TEAM_ID", "VRB34XYF44")
keychain = os.environ.get("KEYCHAIN")

def block(text, ident):
    m = re.search(r"\t\t" + ident + r" /\*.*?\*/ = \{\n.*?\n\t\t\};", text, re.S)
    if not m:
        raise SystemExit("Could not find " + ident)
    return m.group(0)

targets = re.findall(r"\t\t(\w+) /\* NotTheNews \*/ = \{\n\t\t\tisa = PBXNativeTarget;(.*?)\n\t\t\};", s, re.S)
targets = [t for t in targets if "productType = \"com.apple.product-type.application\";" in t[1]]
assert len(targets) == 1, targets
target = block(s, targets[0][0])
configs_id = re.search(r"buildConfigurationList = (\w+)", target).group(1)
configs = re.findall(r"\t\t\t\t(\w+) /\*", block(s, configs_id))
assert len(configs) == 2, configs
for c in configs:
    old = block(s, c)
    new, n1 = re.subn(r"CODE_SIGN_STYLE = .*?;", "CODE_SIGN_STYLE = Manual;", old)
    if n1 == 0:
        new = old.replace("buildSettings = {", "buildSettings = {\n\t\t\t\tCODE_SIGN_STYLE = Manual;", 1)
    new = re.sub(r"\n\t\t\t\t\"?CODE_SIGN_IDENTITY(\[sdk=iphoneos\*\])?\"? = .*?;", "", new)
    new = re.sub(r"\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = .*?;", "", new)
    extra = ('\n\t\t\t\tCODE_SIGN_IDENTITY = "Apple Distribution";'
             '\n\t\t\t\t"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "Apple Distribution";'
             f'\n\t\t\t\tDEVELOPMENT_TEAM = {team};'
             f'\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = {json.dumps(profile)};')
    if keychain:
        extra += f'\n\t\t\t\tOTHER_CODE_SIGN_FLAGS = {json.dumps("--keychain " + keychain)};'
    new = new.replace("CODE_SIGN_STYLE = Manual;", "CODE_SIGN_STYLE = Manual;" + extra, 1)
    s = s.replace(old, new)
open(p, "w").write(s)
print("Manual signing set for the NotTheNews target only.")
