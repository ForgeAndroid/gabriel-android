macro each_type? visit?*
    visit "drawable", VALUE_FILE, _icons, _configs
end macro
macro _icons? visit?*
    visit R_ICON, "icon"
end macro
macro _configs? visit?*
    visit cfg_any, "res/drawable/icon.png"
end macro
resource_ids
