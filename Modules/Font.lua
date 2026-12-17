local ADDON_NAME, ns = ...

local FALLBACK_FONTS = {
	russian = [[Fonts\FRIZQT___CYR.TTF]],
	korean = [[Fonts\2002.TTF]],
	simplifiedchinese = [[Fonts\ARKai_T.TTF]],
	traditionalchinese = [[Fonts\blei00d.TTF]],
}

local fontFamilies = {}
local fontFamilyCount = 0

--[[ namespace:GetFontFamily(_path_, _size_, _flags_) ![](https://img.shields.io/badge/function-blue)
Returns a font family that draws Latin text with `path` and Cyrillic, Korean and Chinese text with the client fonts, all at `size` with `flags`.
Families are cached per path, size and flags.
--]]
function ns:GetFontFamily(path, size, flags)
	local key = path..size..flags
	if not fontFamilies[key] then
		local members = { { alphabet = "roman", file = path, height = size, flags = flags } }
		for alphabet, file in pairs(FALLBACK_FONTS) do
			members[#members + 1] = { alphabet = alphabet, file = file, height = size, flags = flags }
		end
		fontFamilyCount = fontFamilyCount + 1
		fontFamilies[key] = CreateFontFamily(ADDON_NAME.."Font"..fontFamilyCount, members)
	end

	return fontFamilies[key]
end
