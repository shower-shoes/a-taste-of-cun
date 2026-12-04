require('lualibs')

local book = {}
local entries = {}
local volumes = {}
local reused_chunks = {}

for _, range in ipairs({'001-100', '101-200', '201-300', '301-400', '401-500'}) do
    local path = 'src/sumerian-heisig-' .. range .. '.json'
    local volume = assert(utilities.json.load(path), 'Cannot read ' .. path)
    for _, entry in ipairs(volume.entries) do
        assert(entry.order == #entries + 1, 'Out-of-order entry in ' .. path)
        for _, previous in ipairs(entry.prerequisites) do
            assert(entries[previous], 'Missing prerequisite for entry ' .. entry.order)
        end
        entries[entry.order] = entry
    end
    for _, chunk in ipairs(volume.new_helpers or {}) do
        if chunk.sign_name and chunk.glyph and chunk.glyph ~= entries[chunk.introduced_at].glyph then
            for _, number in ipairs(chunk.reused_at or {}) do
                reused_chunks[number] = chunk
            end
        end
    end
    volumes[volume.entries[#volume.entries].order] = volume
end

local special = {
    ['\\'] = '\\textbackslash{}', ['%'] = '\\%', ['#'] = '\\#', ['&'] = '\\&',
    ['_'] = '\\_', ['$'] = '\\$', ['{'] = '\\{', ['}'] = '\\}',
    ['~'] = '\\textasciitilde{}', ['^'] = '\\textasciicircum{}',
}

local function escape(value)
    return (tostring(value):gsub('([\\%%#&_${}~^])', special):gsub('%s+', ' '))
end

local function command(name, ...)
    return '\\' .. name .. '{' .. table.concat({...}, '}{') .. '}'
end

local function sign_name(name)
    return (escape(name):gsub('%.', '.\\allowbreak{}'):gsub('×', '×\\allowbreak{}'))
end

local function component_links(entry)
    local links = {}
    local names = entry.component_keywords or {}
    if entry.graphical_form and entry.graphical_form ~= entry.sign_name then
        links[1] = sign_name(entry.graphical_form)
    end
    for _, number in ipairs(entry.prerequisites) do
        local part = entries[number]
        local name = part.sign_name
        if name == 'SAG@g' and names['@g'] then
            name = '@g'
        end
        local label = names[name] or part.keyword
        links[#links + 1] = command('Part', number, sign_name(name) .. '\\enspace{}' .. escape(label))
    end
    for _, name in ipairs(entry.introduced_helpers or {}) do
        links[#links + 1] = escape(name)
    end
    local chunk = reused_chunks[entry.order]
    if chunk then
        links[#links + 1] = command('Part', chunk.introduced_at,
            sign_name(chunk.sign_name) .. '\\enspace{}' .. escape(chunk.keyword))
    end
    return table.concat(links, '\\enspace{}·\\enspace{}')
end

local function frame_note(entry)
    if entry.kind == 'sequence' then
        return #entry.codepoints .. ' signs'
    end
    if entry.keyword_kind == 'visual' then
        return 'Picture keyword'
    end
    return ''
end

function book.example(number)
    local entry = entries[number]
    tex.sprint(command('ExampleSign', number, entry.glyph, sign_name(entry.sign_name), escape(entry.keyword)))
end

function book.lessons(last)
    local volume = volumes[last]
    for _, section in ipairs(volume.sections) do
        tex.sprint(command('Lesson', section.number, escape(section.title), section.first .. '–' .. section.last))
        for n = section.first, section.last do
            local entry = entries[n]
            tex.sprint(command('SignEntry', n, entry.glyph, escape(entry.keyword),
                sign_name(entry.sign_name), component_links(entry), escape(entry.mnemonic), frame_note(entry)))
        end
    end
end

local alphabet = {['Š'] = 'S~', ['Ḫ'] = 'H~', ['Ĝ'] = 'G~', ['Ŋ'] = 'G~', ['Ù'] = 'U', ['Ú'] = 'U'}

local function sorted_entries(key)
    local sorted = {}
    local keys = {}
    for i, entry in ipairs(entries) do
        sorted[i] = entry
        keys[i] = entry[key]:gsub(utf8.charpattern, alphabet)
    end
    table.sort(sorted, function(a, b)
        if keys[a.order] == keys[b.order] then
            return a.order < b.order
        end
        return keys[a.order] < keys[b.order]
    end)
    return sorted
end

function book.keyword_index()
    for _, entry in ipairs(sorted_entries('keyword')) do
        tex.sprint(command('IndexEntry', entry.order, entry.glyph, escape(entry.keyword), sign_name(entry.sign_name)))
    end
end

local function source_links(entry)
    local links = {}
    local osl = 0
    for _, url in ipairs(entry.sources) do
        local label = 'Source'
        if url:find('/osl/', 1, true) then
            osl = osl + 1
            label = 'OSL'
            if osl == 1 and entry.osl_id then
                label = label .. ' ' .. entry.osl_id
            elseif osl > 1 then
                label = label .. ' ' .. osl
            end
        elseif url:find('cdli.earth/articles/cdlp/', 1, true) then
            label = 'Foxvog'
            if entry.glossary_page then
                label = label .. ' p. ' .. entry.glossary_page
            end
        elseif url:find('etcsl.orinst.ox.ac.uk', 1, true) then
            label = 'ETCSL'
        elseif url:find('/epsd2/', 1, true) then
            label = 'ePSD2'
        elseif url:find('/dcclt/', 1, true) then
            label = 'DCCLT'
        elseif url:find('/dsst/', 1, true) then
            label = 'DSST'
        elseif url:find('unicode.org', 1, true) then
            label = 'Unicode'
        end
        links[#links + 1] = command('SourceLink', escape(url), escape(label))
    end
    return table.concat(links, '\\enspace{}·\\enspace{}')
end

function book.reference_index()
    for _, entry in ipairs(sorted_entries('sign_name')) do
        local form = table.concat(entry.codepoints, ' ')
        if entry.rare_or_alternate then
            form = form .. ' · alternate / uncommon'
        end
        if entry.keyword_kind == 'visual' then
            form = form .. ' · picture keyword'
        end
        if entry.construction_type == 'P' then
            form = form .. ' · sound cue'
        end
        tex.sprint(command('ReferenceEntry', entry.order, entry.glyph, sign_name(entry.sign_name),
            escape(entry.selected_reading), escape(form), source_links(entry)))
    end
end

return book
