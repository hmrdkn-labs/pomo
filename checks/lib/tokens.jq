# problems, css and swift: each reads the slurped token file. tokens-write gives $file, $css and $swift.
def required: {
  color: ["ground", "raised", "ink", "muted", "line", "accent", "on-accent", "danger"],
  type: ["display", "title", "heading", "body", "small"],
  space: [], radius: ["control", "surface"], motion: ["press", "enter", "ease-out"], size: [] };
def styles: ["largeTitle", "title", "title2", "title3", "headline", "subheadline", "body", "callout", "footnote", "caption", "caption2"];
def weights: ["ultraLight", "thin", "light", "regular", "medium", "semibold", "bold", "heavy", "black"];
def reserved: "Any as associatedtype await break case catch class continue default defer deinit do else enum extension fallthrough false fileprivate for func guard if import in init inout internal is let nil operator precedencegroup private protocol public repeat rethrows return self static struct subscript super switch throw throws true try typealias var where while" | split(" ");

def entries($group): .[$group] | to_entries[];
def curve: .motion["ease-out"] | map(tostring) | join(", ");
def rem: "\(. / 16)rem";

def css_colors($mode): entries("color") | {name: .key, value: (.value[$mode] | ascii_downcase)};
def css_rest:
  {name: "font", value: (.["web-font"] // "system-ui, sans-serif")},
  (entries("type") | .value.web as [$size, $line, $weight]
    | {name: "text-\(.key)", value: "\($weight) \($size | rem)/\($line / $size * 1000 | round / 1000) var(--font)"}),
  (("space", "size") as $g | entries($g) | {name: "\($g)-\(.key)", value: (.value | rem)}),
  (entries("radius") | {name: "radius-\(.key)", value: "\(.value)px"}),
  (entries("motion") | select(.key != "ease-out") | {name: "motion-\(.key)", value: "\(.value)ms"}),
  {name: "ease-out", value: "cubic-bezier(\(curve))"};

def camel: split("-") | .[0] + (.[1:] | map((.[:1] | ascii_upcase) + .[1:]) | join(""));
def rgba: "0x" + (.[1:] | ascii_downcase | if length == 6 then . + "ff" else . end);
def swift_values:
  curve as $curve | .color.muted as $muted
  | (entries("color") | "light: \(.value.light | rgba), dark: \(.value.dark | rgba)" as $two
    | {name: .key, value: (if .key == "line"
        then "Color(\n        \($two), strong: (\($muted.light | rgba), \($muted.dark | rgba)))"
        else "Color(\($two))" end)}),
  (entries("type") | {name: "\(.key)-font", value: ("Font.\(.value.apple)" + (.value.weight | if . then ".weight(.\(.))" else "" end))}),
  (entries("space") | {name: "space-\(.key)", type: ": CGFloat", value}),
  (("radius", "size") as $g | entries($g) | {name: "\(.key)-\($g)", type: ": CGFloat", value}),
  (entries("motion") | select(.key != "ease-out")
    | {name: .key, value: "Animation.timingCurve(\($curve), duration: \(.value / 1000))"})
  | .name |= camel;

# A test that fails, gives nothing or is an error becomes the sentence.
def need(test; $say): if first((test?), false) then empty else $say end;
def number($low; $high): type == "number" and . >= $low and . <= $high;
def colour: test("\\A#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})\\z");

def shape:
  . as $t | required as $required
  | ((keys - ($required | keys) - ["about", "contrast", "theme-attribute", "web-font"])[]
      | "\(tojson) is not a key of a token file: remove it or fix its name"),
    ($required | to_entries[] as {key: $g, value: $names}
      | if ($t[$g] | type) != "object" then "has no group '\($g)': add it, as in docs/templates/tokens.json"
        else ($names - ($t[$g] | keys))[] | "'\($g)' has no role '\(.)': add it" end),
    need(.["theme-attribute"] | . == null or test("\\Adata-[a-z][a-z-]*\\z"); "'theme-attribute' is not a data attribute: write one such as \"data-theme\""),
    need(.["web-font"] | . == null or test("\\A[A-Za-z0-9 ,\"_-]{1,69}\\z"); "'web-font' is not a list of font names in at most 69 letters: write one such as \"Inter, system-ui, sans-serif\""),
    need(.contrast | type == "array" and length > 0; "has no list 'contrast': list the pairs that stand on each other, as [\"ink\", \"ground\", 4.5]"),
    (("color", "type", "space", "radius", "size", "motion") as $g | .[$g] | objects | to_entries[]
      | .key as $k | "\($g) \($k | tojson)" as $what | .value
      | need($k | test(if $g == "space" then "\\A[a-z0-9]+(-[a-z0-9]+)*\\z" else "\\A[a-z][a-z0-9]*(-[a-z0-9]+)*\\z" end);
          "\($what) is not a name: use small letters, digits and single hyphens"),
        if $g == "color" then ("light", "dark") as $mode
          | need(.[$mode] | colour; "\($what) has no \($mode) colour that can be read: write \"\($mode)\": \"#rrggbb\" or \"#rrggbbaa\"")
        elif $g == "type" then
          need($css == "" or (.web | type == "array" and length == 3 and (.[0] | number(1; 1000)) and (.[1] | number(1; 1000)) and (.[2] | number(1; 1000)));
            "\($what) has no web size that can be read: write \"web\": [size, line, weight]"),
          need($swift == "" or (.apple | IN(styles[])); "\($what) names no text style of Apple: write \"apple\": one of \(styles | join(", "))"),
          need(.weight | . == null or IN(weights[]); "\($what) has a weight Apple does not have: leave it out, or use one of \(weights | join(", "))")
        elif $k == "ease-out" and $g == "motion" then
          need(type == "array" and length == 4 and all(.[]; number(-10; 10)) and all(.[0, 2]; number(0; 1));
            "\($what) is not a curve: write [x1, y1, x2, y2], with each x from 0 to 1")
        else need(number(0; 10000); "\($what) is not a number from 0 to 10000: write one") end);

def twice(values; $kind): [values.name] | group_by(.)[] | select(length > 1)
  | "two tokens are both named '\(.[0])' in the \($kind): rename one";
def light: .[1:] | ascii_downcase | explode | map(if . > 57 then . - 87 else . - 48 end)
  | [.[0] * 16 + .[1], .[2] * 16 + .[3], .[4] * 16 + .[5]]
  | map(. / 255 | if . <= 0.04045 then . / 12.92 else pow((. + 0.055) / 1.055; 2.4) end)
  | 0.2126 * .[0] + 0.7152 * .[1] + 0.0722 * .[2];
def weak:
  .color as $color | .contrast[] | . as $pair
  | if (type == "array" and length == 3 and (.[:2] | all(type == "string")) and (.[2] | number(1; 21))) | not
    then "the pair \(tojson) cannot be read: write [\"ink\", \"ground\", 4.5]"
    elif .[:2] - ($color | keys) != [] then (.[:2] - ($color | keys))[]
      | "the pair \($pair | tojson) names the colour \(tojson), which is not there: fix the name or add the colour"
    elif any(.[:2][]; $color[.] | .light, .dark | length > 7)
    then "the pair \(tojson) uses a colour with alpha, whose contrast depends on what is under it: name colours without alpha"
    else ("light", "dark") as $mode | (.[:2] | map($color[.][$mode] | light) | sort | (.[1] + 0.05) / (.[0] + 0.05)) as $ratio
      | select($ratio < $pair[2])
      | "'\($pair[0])' on '\($pair[1])' is \($ratio * 100 | floor / 100) in \($mode), under \($pair[2]): change one of the two" end;

def token_file: .[0] | .size //= {};
def problems:
  if length != 1 or (.[0] | type) != "object" then "is not one JSON object: start from docs/templates/tokens.json"
  else token_file | [shape] as $shape
    | if $shape != [] then $shape[] else
        (select($css != "") | twice(css_colors("light"), css_rest; "CSS")), (select($swift != "") | twice(swift_values; "Swift")), weak end end
  | "\($file):1: \(.)";

def css:
  token_file | .["theme-attribute"] as $attribute
  | def block($selector; $scheme; $values; $in):
      "\($in)\($selector) {", ($scheme | select(.) | "\($in)  color-scheme: \(.);"), ($values[] | "\($in)  --\(.name): \(.value);"), "\($in)}";
  "/* Made from \($file) by checks/lib/tokens-write. Do not edit. */",
  block(":root"; "light dark"; [css_colors("light"), css_rest]; ""),
  "@media (prefers-color-scheme: dark) {", block(":root"; null; [css_colors("dark")]; "  "), "}",
  (select($attribute) | ("light", "dark") as $mode | block("[\($attribute)=\"\($mode)\"]"; $mode; [css_colors($mode)]; "")),
  "@media (prefers-contrast: more) {",
  block(if $attribute then ":root,\n  [\($attribute)]" else ":root" end; null; [{name: "line", value: "var(--muted)"}]; "  "), "}";

def swift:
  token_file | "import SwiftUI

/// Made from \($file) by checks/lib/tokens-write. Do not edit.
public enum Tokens {",
  (swift_values | (if IN(.name; reserved[]) then .name = "`\(.name)`" else . end)
    | "    public static let \(.name)\(.type // "") = \(.value)"),
  "}

#if os(macOS)
    private typealias PlatformColor = NSColor
#else
    private typealias PlatformColor = UIColor
#endif

extension Color {
    fileprivate init(light: UInt32, dark: UInt32, strong: (light: UInt32, dark: UInt32)? = nil) {
        let strong = strong ?? (light, dark)
        #if os(macOS)
            self.init(
                nsColor: NSColor(name: nil) { @Sendable appearance in
                    let best = appearance.bestMatch(from: [
                        .aqua, .darkAqua, .accessibilityHighContrastAqua,
                        .accessibilityHighContrastDarkAqua,
                    ])
                    switch best {
                    case .darkAqua: return NSColor(rgba: dark)
                    case .accessibilityHighContrastAqua: return NSColor(rgba: strong.light)
                    case .accessibilityHighContrastDarkAqua: return NSColor(rgba: strong.dark)
                    default: return NSColor(rgba: light)
                    }
                })
        #else
            self.init(
                uiColor: UIColor { @Sendable traits in
                    let pair = traits.accessibilityContrast == .high ? strong : (light, dark)
                    return UIColor(rgba: traits.userInterfaceStyle == .dark ? pair.1 : pair.0)
                })
        #endif
    }
}

extension PlatformColor {
    nonisolated fileprivate convenience init(rgba: UInt32) {
        self.init(
            red: CGFloat(rgba >> 24) / 255, green: CGFloat(rgba >> 16 & 0xFF) / 255,
            blue: CGFloat(rgba >> 8 & 0xFF) / 255, alpha: CGFloat(rgba & 0xFF) / 255)
    }
}";
