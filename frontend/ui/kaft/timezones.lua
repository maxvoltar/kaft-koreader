--[[--
The time zone, picked by hand. Kaft keeps to it, whatever zone the system has: the system corrects its clock
over Wi-Fi, which would undo a time that was set by hand to make up for the wrong zone.
The same list as Kaft for CrossPoint (src/util/Timezones.cpp).
]]

local ffi = require("ffi")
local C = ffi.C
require("ffi/posix_h")
ffi.cdef[[void tzset(void);]]

local TimeZones = {}

-- Name, POSIX rule (with daylight saving time), standard offset in quarters of an hour
TimeZones.list = {
    { "Midway", "SST11", -44 },
    { "Honolulu", "HST10", -40 },
    { "Anchorage", "AKST9AKDT,M3.2.0,M11.1.0", -36 },
    { "Los Angeles / Vancouver", "PST8PDT,M3.2.0,M11.1.0", -32 },
    { "Denver / Edmonton", "MST7MDT,M3.2.0,M11.1.0", -28 },
    { "Phoenix", "MST7", -28 },
    { "Chicago / Winnipeg", "CST6CDT,M3.2.0,M11.1.0", -24 },
    { "Mexico City", "CST6", -24 },
    { "New York / Toronto", "EST5EDT,M3.2.0,M11.1.0", -20 },
    { "Bogota / Lima", "COT5", -20 },
    { "Halifax", "AST4ADT,M3.2.0,M11.1.0", -16 },
    { "Caracas / La Paz", "VET4", -16 },
    { "Santiago", "CLT4CLST,M9.1.6/24,M4.1.6/24", -16 },
    { "St. John's", "NST3:30NDT,M3.2.0,M11.1.0", -14 },
    { "Buenos Aires / Montevideo", "ART3", -12 },
    { "Sao Paulo", "BRT3", -12 },
    { "Azores", "AZOT1AZOST,M3.5.0/0,M10.5.0/1", -4 },
    { "UTC", "UTC0", 0 },
    { "London / Dublin / Lisbon", "GMT0BST,M3.5.0/1,M10.5.0", 0 },
    { "Berlin / Paris / Madrid / Rome", "CET-1CEST,M3.5.0,M10.5.0/3", 4 },
    { "Lagos / Algiers", "WAT-1", 4 },
    { "Athens / Helsinki / Kyiv", "EET-2EEST,M3.5.0/3,M10.5.0/4", 8 },
    { "Cairo", "EET-2EEST,M4.5.5/0,M10.5.4/24", 8 },
    { "Jerusalem", "IST-2IDT,M3.4.4/26,M10.5.0", 8 },
    { "Johannesburg", "SAST-2", 8 },
    { "Moscow / Istanbul / Riyadh", "MSK-3", 12 },
    { "Nairobi", "EAT-3", 12 },
    { "Tehran", "IRST-3:30", 14 },
    { "Dubai / Tbilisi", "GST-4", 16 },
    { "Kabul", "AFT-4:30", 18 },
    { "Karachi / Tashkent", "PKT-5", 20 },
    { "India / Colombo", "IST-5:30", 22 },
    { "Kathmandu", "NPT-5:45", 23 },
    { "Dhaka / Almaty", "BST-6", 24 },
    { "Yangon", "MMT-6:30", 26 },
    { "Bangkok / Jakarta / Hanoi", "ICT-7", 28 },
    { "China / Hong Kong / Taipei", "CST-8", 32 },
    { "Singapore / Manila / Kuala Lumpur", "SGT-8", 32 },
    { "Perth", "AWST-8", 32 },
    { "Tokyo / Seoul", "JST-9", 36 },
    { "Darwin", "ACST-9:30", 38 },
    { "Adelaide", "ACST-9:30ACDT,M10.1.0,M4.1.0/3", 38 },
    { "Brisbane / Guam", "AEST-10", 40 },
    { "Sydney / Melbourne", "AEST-10AEDT,M10.1.0,M4.1.0/3", 40 },
    { "Honiara / Noumea", "SBT-11", 44 },
    { "Auckland", "NZST-12NZDT,M9.5.0,M4.1.0/3", 48 },
    { "Fiji", "FJT-12", 48 },
    { "Nuku'alofa", "TOT-13", 52 },
    { "Kiritimati", "LINT-14", 56 },
    { "UTC-12:00", "UTC12", -48 },
    { "UTC-11:30", "UTC11:30", -46 },
    { "UTC-11:00", "UTC11", -44 },
    { "UTC-10:30", "UTC10:30", -42 },
    { "UTC-10:00", "UTC10", -40 },
    { "UTC-09:30", "UTC9:30", -38 },
    { "UTC-09:00", "UTC9", -36 },
    { "UTC-08:30", "UTC8:30", -34 },
    { "UTC-08:00", "UTC8", -32 },
    { "UTC-07:30", "UTC7:30", -30 },
    { "UTC-07:00", "UTC7", -28 },
    { "UTC-06:30", "UTC6:30", -26 },
    { "UTC-06:00", "UTC6", -24 },
    { "UTC-05:30", "UTC5:30", -22 },
    { "UTC-05:00", "UTC5", -20 },
    { "UTC-04:30", "UTC4:30", -18 },
    { "UTC-04:00", "UTC4", -16 },
    { "UTC-03:30", "UTC3:30", -14 },
    { "UTC-03:00", "UTC3", -12 },
    { "UTC-02:30", "UTC2:30", -10 },
    { "UTC-02:00", "UTC2", -8 },
    { "UTC-01:30", "UTC1:30", -6 },
    { "UTC-01:00", "UTC1", -4 },
    { "UTC-00:30", "UTC0:30", -2 },
    { "UTC+00:30", "UTC-0:30", 2 },
    { "UTC+01:00", "UTC-1", 4 },
    { "UTC+01:30", "UTC-1:30", 6 },
    { "UTC+02:00", "UTC-2", 8 },
    { "UTC+02:30", "UTC-2:30", 10 },
    { "UTC+03:00", "UTC-3", 12 },
    { "UTC+03:30", "UTC-3:30", 14 },
    { "UTC+04:00", "UTC-4", 16 },
    { "UTC+04:30", "UTC-4:30", 18 },
    { "UTC+05:00", "UTC-5", 20 },
    { "UTC+05:30", "UTC-5:30", 22 },
    { "UTC+05:45", "UTC-5:45", 23 },
    { "UTC+06:00", "UTC-6", 24 },
    { "UTC+06:30", "UTC-6:30", 26 },
    { "UTC+07:00", "UTC-7", 28 },
    { "UTC+07:30", "UTC-7:30", 30 },
    { "UTC+08:00", "UTC-8", 32 },
    { "UTC+08:30", "UTC-8:30", 34 },
    { "UTC+08:45", "UTC-8:45", 35 },
    { "UTC+09:00", "UTC-9", 36 },
    { "UTC+09:30", "UTC-9:30", 38 },
    { "UTC+10:00", "UTC-10", 40 },
    { "UTC+10:30", "UTC-10:30", 42 },
    { "UTC+11:00", "UTC-11", 44 },
    { "UTC+11:30", "UTC-11:30", 46 },
    { "UTC+12:00", "UTC-12", 48 },
    { "UTC+12:30", "UTC-12:30", 50 },
    { "UTC+12:45", "UTC-12:45", 51 },
    { "UTC+13:00", "UTC-13", 52 },
    { "UTC+13:30", "UTC-13:30", 54 },
    { "UTC+14:00", "UTC-14", 56 },
}

local function current()
    local name = G_reader_settings:readSetting("kaft_time_zone")
    for _i, zone in ipairs(TimeZones.list) do
        if zone[1] == name then return zone end
    end
end

--- "UTC+5:30"
function TimeZones.offset(quarters)
    if quarters == 0 then return "UTC" end
    local q = math.abs(quarters)
    return string.format("UTC%s%d:%02d", quarters < 0 and "-" or "+", math.floor(q / 4), q % 4 * 15)
end

--- The name of the zone. Before one is picked: the offset that the system uses now.
function TimeZones.text()
    local zone = current()
    if zone then return zone[1] end
    local sign, h, m = os.date("%z"):match("([+-])(%d%d)(%d%d)")
    if not sign then return "UTC" end
    local quarters = tonumber(h) * 4 + math.floor(tonumber(m) / 15)
    return TimeZones.offset(sign == "-" and -quarters or quarters)
end

--- At the start, and after picking another one.
function TimeZones.apply()
    local zone = current()
    if not zone then return end
    C.setenv("TZ", zone[2], 1)
    C.tzset()
end

return TimeZones
