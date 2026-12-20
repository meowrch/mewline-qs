#!/usr/bin/env python3
"""Emit the emoji picker catalogue as JSON: [{"char", "name", "group"}].

Pure stdlib (unicodedata) — no network, no cache files, no font queries.
Skin-tone modifiers and ZWJ sequences are intentionally skipped: the picker
shows one base glyph per name, so search stays predictable. Groups follow
the Unicode block the glyph lives in — codepoint order inside a group is
the same flow the standard emoji tables use.
"""
import json
import sys
import unicodedata

# Ordered blocks: the picker lists them in this order, each block becomes a
# section header. Block boundaries are Unicode blocks, so some CLDR
# categories share a section (e.g. food inside the 1F330-1F37F range).
RANGES = (
    ("Smileys & Emotion", ((0x1F600, 0x1F64F),)),
    ("People, Hands & Animals", ((0x1F900, 0x1F9FF),)),
    ("People & Body", ((0x1F440, 0x1F4AA),)),
    ("Animals & Nature", ((0x1F300, 0x1F321), (0x1F400, 0x1F43F), (0x1F490, 0x1F490), (0x1F980, 0x1F9AA))),
    ("Food & Drink", ((0x1F330, 0x1F37F), (0x1F940, 0x1F96F))),
    ("Sports & Activity", ((0x1F380, 0x1F39F), (0x1F3C0, 0x1F3D0), (0x1F93A, 0x1F93F))),
    ("Travel & Places", ((0x1F680, 0x1F6FF), (0x1F3E0, 0x1F3F0), (0x1F5FA, 0x1F5FF), (0x1F6D0, 0x1F6DF), (0x1F6DD, 0x1F6DF))),
    ("Objects", ((0x1F4A0, 0x1F4FF), (0x1F460, 0x1F480), (0x1F5A0, 0x1F5FA), (0x1F9C0, 0x1F9CF), (0x1FA70, 0x1FAFF), (0x1F560, 0x1F57F))),
    ("Symbols & Signs", ((0x2600, 0x27BF), (0x2190, 0x21FF), (0x2300, 0x23FF), (0x25A0, 0x25FF), (0x2B00, 0x2BFF), (0x2900, 0x297F), (0x1F500, 0x1F53F), (0x1F540, 0x1F55F), (0x1F570, 0x1F59F), (0x1F000, 0x1F1FF), (0x1F200, 0x1F2FF))),
)

# Chars that only render as color emoji with an explicit presentation
# selector appended.
FE0F_BLOCKS = tuple(
    (lo, hi) for name, blocks in RANGES for lo, hi in blocks if lo >= 0x2100 and hi <= 0x2BFF
)
SKIP_SUBSTRINGS = ("VARIATION", "COMBINING", "REGIONAL INDICATOR")

# Country/region flags are two REGIONAL INDICATOR letters (e.g. 🇷🇺 = U+1F1F7
# U+1F1FA); the single letters above are skipped, so the pairs are generated
# from ISO 3166-1 alpha-2 codes and searchable by country name.
FLAG_COUNTRIES = """AF Afghanistan
AL Albania
DZ Algeria
AS American Samoa
AD Andorra
AO Angola
AI Anguilla
AQ Antarctica
AG Antigua and Barbuda
AR Argentina
AM Armenia
AW Aruba
AU Australia
AT Austria
AZ Azerbaijan
BS Bahamas
BH Bahrain
BD Bangladesh
BB Barbados
BY Belarus
BE Belgium
BZ Belize
BJ Benin
BM Bermuda
BT Bhutan
BO Bolivia, Plurinational State of
BQ Bonaire, Sint Eustatius and Saba
BA Bosnia and Herzegovina
BW Botswana
BV Bouvet Island
BR Brazil
IO British Indian Ocean Territory
BN Brunei Darussalam
BG Bulgaria
BF Burkina Faso
BI Burundi
CV Cabo Verde
KH Cambodia
CM Cameroon
CA Canada
KY Cayman Islands
CF Central African Republic
TD Chad
CL Chile
CN China
CX Christmas Island
CC Cocos (Keeling) Islands
CO Colombia
KM Comoros
CG Congo
CD Congo, The Democratic Republic of the
CK Cook Islands
CR Costa Rica
HR Croatia
CU Cuba
CW Curaçao
CY Cyprus
CZ Czechia
CI Côte d'Ivoire
DK Denmark
DJ Djibouti
DM Dominica
DO Dominican Republic
EC Ecuador
EG Egypt
SV El Salvador
GQ Equatorial Guinea
ER Eritrea
EE Estonia
SZ Eswatini
ET Ethiopia
EU European Union
FK Falkland Islands (Malvinas)
FO Faroe Islands
FJ Fiji
FI Finland
FR France
GF French Guiana
PF French Polynesia
TF French Southern Territories
GA Gabon
GM Gambia
GE Georgia
DE Germany
GH Ghana
GI Gibraltar
GR Greece
GL Greenland
GD Grenada
GP Guadeloupe
GU Guam
GT Guatemala
GG Guernsey
GN Guinea
GW Guinea-Bissau
GY Guyana
HT Haiti
HM Heard Island and McDonald Islands
VA Holy See (Vatican City State)
HN Honduras
HK Hong Kong
HU Hungary
IS Iceland
IN India
ID Indonesia
IR Iran, Islamic Republic of
IQ Iraq
IE Ireland
IM Isle of Man
IL Israel
IT Italy
JM Jamaica
JP Japan
JE Jersey
JO Jordan
KZ Kazakhstan
KE Kenya
KI Kiribati
KP Korea, Democratic People's Republic of
KR Korea, Republic of
KW Kuwait
KG Kyrgyzstan
LA Lao People's Democratic Republic
LV Latvia
LB Lebanon
LS Lesotho
LR Liberia
LY Libya
LI Liechtenstein
LT Lithuania
LU Luxembourg
MO Macao
MG Madagascar
MW Malawi
MY Malaysia
MV Maldives
ML Mali
MT Malta
MH Marshall Islands
MQ Martinique
MR Mauritania
MU Mauritius
YT Mayotte
MX Mexico
FM Micronesia, Federated States of
MD Moldova, Republic of
MC Monaco
MN Mongolia
ME Montenegro
MS Montserrat
MA Morocco
MZ Mozambique
MM Myanmar
NA Namibia
NR Nauru
NP Nepal
NL Netherlands
NC New Caledonia
NZ New Zealand
NI Nicaragua
NE Niger
NG Nigeria
NU Niue
NF Norfolk Island
MK North Macedonia
MP Northern Mariana Islands
NO Norway
OM Oman
PK Pakistan
PW Palau
PS Palestine, State of
PA Panama
PG Papua New Guinea
PY Paraguay
PE Peru
PH Philippines
PN Pitcairn
PL Poland
PT Portugal
PR Puerto Rico
QA Qatar
RO Romania
RU Russian Federation
RW Rwanda
RE Réunion
BL Saint Barthélemy
SH Saint Helena, Ascension and Tristan da Cunha
KN Saint Kitts and Nevis
LC Saint Lucia
MF Saint Martin (French part)
PM Saint Pierre and Miquelon
VC Saint Vincent and the Grenadines
WS Samoa
SM San Marino
ST Sao Tome and Principe
SA Saudi Arabia
SN Senegal
RS Serbia
SC Seychelles
SL Sierra Leone
SG Singapore
SX Sint Maarten (Dutch part)
SK Slovakia
SI Slovenia
SB Solomon Islands
SO Somalia
ZA South Africa
GS South Georgia and the South Sandwich Islands
SS South Sudan
ES Spain
LK Sri Lanka
SD Sudan
SR Suriname
SJ Svalbard and Jan Mayen
SE Sweden
CH Switzerland
SY Syrian Arab Republic
TW Taiwan, Province of China
TJ Tajikistan
TZ Tanzania, United Republic of
TH Thailand
TL Timor-Leste
TG Togo
TK Tokelau
TO Tonga
TT Trinidad and Tobago
TN Tunisia
TM Turkmenistan
TC Turks and Caicos Islands
TV Tuvalu
TR Türkiye
UG Uganda
UA Ukraine
AE United Arab Emirates
GB United Kingdom
UN United Nations
US United States
UM United States Minor Outlying Islands
UY Uruguay
UZ Uzbekistan
VU Vanuatu
VE Venezuela, Bolivarian Republic of
VN Viet Nam
VG Virgin Islands, British
VI Virgin Islands, U.S.
WF Wallis and Futuna
EH Western Sahara
YE Yemen
ZM Zambia
ZW Zimbabwe
AX Åland Islands"""


# Shorter common names for the flags people actually search for.
FLAG_COMMON_NAMES = {
    "BO": "Bolivia",
    "BN": "Brunei",
    "CD": "DR Congo",
    "CG": "Congo",
    "CI": "Ivory Coast",
    "CZ": "Czechia",
    "FM": "Micronesia",
    "GB": "United Kingdom",
    "IR": "Iran",
    "KP": "North Korea",
    "KR": "South Korea",
    "LA": "Laos",
    "MD": "Moldova",
    "MK": "North Macedonia",
    "PS": "Palestine",
    "RU": "Russia",
    "SY": "Syria",
    "SZ": "Eswatini",
    "TL": "Timor-Leste",
    "TR": "Turkey",
    "TW": "Taiwan",
    "TZ": "Tanzania",
    "US": "United States",
    "VA": "Vatican City",
    "VE": "Venezuela",
    "VN": "Vietnam",
}


# Extra search terms: ISO codes are always included automatically, plus the
# common names/short forms people actually type (USA, America, UK, UAE, ...).
FLAG_ALIASES = {
    "AE": ("UAE", "Emirates"),
    "CD": ("DRC", "Congo-Kinshasa"),
    "CG": ("Congo-Brazzaville",),
    "CZ": ("Czech Republic",),
    "GB": ("UK", "Britain", "Great Britain"),
    "KR": ("Korea",),
    "KP": ("Korea",),
    "NL": ("Holland",),
    "RU": ("Russian Federation",),
    "TR": ("Türkiye",),
    "US": ("USA", "America", "United States of America"),
}


def flag_char(code):
    return "".join(chr(0x1F1E6 + ord(c) - ord("A")) for c in code.upper())


def is_emoji_presentation(cp):
    return any(lo <= cp <= hi for lo, hi in FE0F_BLOCKS)


def collect():
    rows = []
    seen_names = set()
    for group_index, (group_name, blocks) in enumerate(RANGES):
        for lo, hi in blocks:
            for cp in range(lo, hi + 1):
                ch = chr(cp)
                if unicodedata.category(ch) not in ("So", "Sk"):
                    continue
                name = unicodedata.name(ch, "")
                if not name or any(s in name for s in SKIP_SUBSTRINGS):
                    continue
                char = ch + ("\uFE0F" if is_emoji_presentation(cp) else "")
                label = name.replace("_", " ").title()
                if label in seen_names:
                    continue
                seen_names.add(label)
                rows.append({"char": char, "name": label,
                             "group": group_name, "order": (group_index, cp)})
    flag_group_index = len(RANGES)
    flag_order = 0
    for line in FLAG_COUNTRIES.strip().splitlines():
        code, _, country = line.strip().partition(" ")
        if len(code) != 2 or not country:
            continue
        label = "Flag: " + FLAG_COMMON_NAMES.get(code, country)
        if label in seen_names:
            continue
        seen_names.add(label)
        keywords = [code.upper()] + list(FLAG_ALIASES.get(code.upper(), ()))
        rows.append({"char": flag_char(code), "name": label,
                     "group": "Flags", "keywords": keywords,
                     "order": (flag_group_index, flag_order)})
        flag_order += 1

    rows.sort(key=lambda item: item["order"])
    for item in rows:
        del item["order"]
    return rows


if __name__ == "__main__":
    print(json.dumps(collect(), ensure_ascii=False))
