local driver
local resourceName = GetCurrentResourceName()

PauseDB = {}

local function reportError(sql, err)
    print(('^1[f5_pausemenu] SQL failed: %s | %s^7'):format(tostring(err), (sql:gsub('%s+', ' '):sub(1, 300))))
end

function PauseDB.Ready(callback)
    CreateThread(function()
        for _ = 1, 300 do
            for _, name in ipairs({ 'oxmysql', 'mysql-async', 'ghmattimysql' }) do
                if GetResourceState(name) == 'started' then driver = name break end
            end
            if driver then break end
            Wait(100)
        end
        if not driver then
            reportError('', 'No MySQL resource is started (oxmysql, mysql-async or ghmattimysql).')
            return callback(false)
        end
        if driver == 'mysql-async' then
            local ready = false
            for _ = 1, 100 do
                local ok, result = pcall(function() return exports['mysql-async']:is_ready() end)
                if ok and result then ready = true break end
                Wait(100)
            end
            if not ready then reportError('', 'mysql-async did not become ready.') return callback(false) end
        end
        print('^2[f5_pausemenu] SQL bridge: ' .. driver .. '^7')
        callback(true)
    end)
end

local function run(sql, params, write)
    if not driver or GetResourceState(driver) ~= 'started' then
        reportError(sql, 'The SQL resource is unavailable.')
        return nil
    end
    local pending = promise.new()
    local completed = false
    local function finish(result, err)
        if completed then return end
        completed = true
        if err or result == nil or result == false then
            reportError(sql, err or 'No result.')
            pending:resolve({})
        else
            if write and type(result) == 'table' then result = result.affectedRows end
            pending:resolve({ result = result })
        end
    end
    local ok, err = pcall(function()
        if driver == 'oxmysql' then
            if write then exports.oxmysql:update(sql, params or {}, finish, resourceName, true)
            else exports.oxmysql:query(sql, params or {}, finish, resourceName, true) end
        elseif driver == 'mysql-async' then
            if write then exports['mysql-async']:mysql_execute(sql, params or {}, finish)
            else exports['mysql-async']:mysql_fetch_all(sql, params or {}, finish) end
        else
            exports.ghmattimysql:execute(sql, params or {}, finish)
        end
    end)
    if not ok then finish(nil, err) end
    SetTimeout(30000, function()
        if not completed then
            driver = nil
            finish(nil, 'Timed out after 30 s.')
        end
    end)
    return Citizen.Await(pending).result
end

function PauseDB.Query(sql, params) return run(sql, params, false) end
function PauseDB.Execute(sql, params) return run(sql, params, true) end

local function ensureTable(name, statement)
    local columns, key = {}, nil
    for line in statement:gmatch('[^\r\n]+') do
        local column = line:match('^%s+([%w_]+)%s')
        if column then
            local definition = line:match('^%s*(.-)%s*$'):gsub(',$', '')
            if definition:find('PRIMARY KEY', 1, true) then key = column definition = definition:gsub('%s*PRIMARY KEY', '') end
            columns[column] = definition
        end
    end
    if not key then return false, 'install.sql has no key for ' .. name end
    for attempt = 1, 2 do
        local rows = PauseDB.Query('SELECT COLUMN_NAME AS name FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = @table', { ['@table'] = name })
        if type(rows) ~= 'table' then return false, 'Could not inspect ' .. name end
        local present, missing = {}, {}
        for _, row in ipairs(rows) do present[row.name or row.COLUMN_NAME] = true end
        if #rows == 0 then missing[1] = statement
        else
            for column, definition in pairs(columns) do
                if not present[column] then missing[#missing + 1] = ('ALTER TABLE %s ADD COLUMN %s'):format(name, definition) end
            end
        end
        if #missing == 0 then
            for indexAttempt = 1, 2 do
                local indexes = PauseDB.Query('SHOW INDEX FROM ' .. name)
                if type(indexes) ~= 'table' then return false, 'Could not inspect indexes of ' .. name end
                local unique = {}
                for _, index in ipairs(indexes) do
                    if tonumber(index.Non_unique) == 0 then
                        unique[index.Key_name] = unique[index.Key_name] or {}
                        table.insert(unique[index.Key_name], index.Column_name)
                    end
                end
                for _, index in pairs(unique) do if #index == 1 and index[1] == key then return true end end
                if indexAttempt == 2 then return false, 'Missing unique key on ' .. name .. '.' .. key end
                if PauseDB.Execute(('ALTER TABLE %s ADD UNIQUE KEY %s_unique (%s)'):format(name, key, key)) == nil then
                    return false, 'Could not repair the unique key on ' .. name
                end
            end
        end
        if attempt == 2 then return false, name .. ' is still incomplete after repair' end
        for _, sql in ipairs(missing) do
            if PauseDB.Execute(sql) == nil then return false, 'Could not repair ' .. name end
        end
    end
end

function PauseDB.EnsureSchema()
    local sql = LoadResourceFile(resourceName, 'install.sql')
    if not sql then return false, 'install.sql is missing' end
    local found = 0
    for statement in sql:gmatch('CREATE TABLE IF NOT EXISTS[^;]+;') do
        local name = statement:match('CREATE TABLE IF NOT EXISTS ([%w_]+)')
        found = found + 1
        local ok, err = ensureTable(name, statement)
        if not ok then return false, err end
    end
    if found == 0 then return false, 'install.sql has no tables' end
    return true
end
