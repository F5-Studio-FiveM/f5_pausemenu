PauseValidation = {}

function PauseValidation.finite(value, low, high)
    return type(value) == 'number' and value == value and value >= low and value <= high
end

function PauseValidation.rules(tabs)
    if type(tabs) ~= 'table' or #tabs < 1 or #tabs > Config.MaxTabs then
        return nil, 'Keep between 1 and ' .. Config.MaxTabs .. ' sections.'
    end
    local cleaned, seen, count = {}, {}, 0
    local icons = { rules = true, shield = true, compass = true, car = true, anchor = true, building = true, medical = true, info = true, book = true }
    for key in pairs(tabs) do
        if type(key) ~= 'number' or key % 1 ~= 0 or key < 1 or key > #tabs then return nil, 'Invalid sections.' end
        count = count + 1
    end
    if count ~= #tabs then return nil, 'Invalid sections.' end
    for _, tab in ipairs(tabs) do
        if type(tab) ~= 'table' or type(tab.id) ~= 'string' or not tab.id:match('^[%w%-]+$') or #tab.id > 48 or seen[tab.id] then
            return nil, 'Invalid section identifier.'
        end
        if type(tab.title) ~= 'string' or #tab.title > 160 or tab.title:find('[%z\1-\8\11\12\14-\31]') then return nil, 'Invalid section title.' end
        local title = tab.title:match('^%s*(.-)%s*$')
        local titleLength = utf8.len(title)
        if not titleLength or titleLength < 1 or titleLength > 60 then return nil, 'Section titles need 1 to 60 characters.' end
        if type(tab.content) ~= 'string' or #tab.content > Config.RulesLimit * 4 then return nil, 'Section is too long.' end
        local length = utf8.len(tab.content)
        if not length or length > Config.RulesLimit or tab.content:find('%z') then return nil, 'Invalid section content.' end
        if not icons[tab.icon] then return nil, 'Choose a supported icon.' end
        seen[tab.id] = true
        cleaned[#cleaned + 1] = { id = tab.id, title = title, icon = tab.icon, content = tab.content }
    end
    return cleaned
end

function PauseValidation.preferences(input)
    if type(input) ~= 'table' then return nil end
    if type(input.accent) ~= 'string' or not input.accent:match('^#%x%x%x%x%x%x$') then return nil end
    if not PauseValidation.finite(input.volume, 0, 10) then return nil end
    if type(input.postals) ~= 'boolean' or type(input.route) ~= 'boolean' or type(input.reducedMotion) ~= 'boolean' then return nil end
    if input.routeColor ~= 'menu' and input.routeColor ~= 'blue' and input.routeColor ~= 'white' then return nil end
    return { accent = input.accent, volume = input.volume, postals = input.postals, route = input.route, routeColor = input.routeColor, reducedMotion = input.reducedMotion }
end

local panelValues = { layout = { 'tabs', 'sidebar' }, corners = { 'sharp', 'round' }, menuScale = { .65, .85, 1, 1.15 }, textScale = { .9, 1.15, 1.35, 1.5 }, blur = { true, false } }

function PauseValidation.panel(input)
    if type(input) ~= 'table' then return nil end
    local panel = {}
    for key, value in pairs(input) do
        local allowed = panelValues[key]
        if not allowed then return nil end
        for _, option in ipairs(allowed) do
            if value == option then panel[key] = value break end
        end
        if panel[key] == nil then return nil end
    end
    return panel
end
