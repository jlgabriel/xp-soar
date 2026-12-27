-- What both instruments share is one text in two places: corrected in one, it is to be copied to the other.
test("the known places", function()
    same(bytes_of("XPSoar/places.lua") == bytes_of("XPSoar7/places.lua"), true, "the two places.lua the same")
end)

test("the vario, the netto and the speed to fly", function()
    local seven = assert(bytes_of("XPSoar7/air.lua"):match("%-%- SAME AS XPSoar%.lua FROM HERE\n(.-)%-%- TO HERE"))
    assert(#seven > 5000)
    same(bytes_of("XPSoar/XPSoar.lua"):find(seven, 1, true) ~= nil, true, "air.lua's part word for word in XPSoar.lua")
end)
