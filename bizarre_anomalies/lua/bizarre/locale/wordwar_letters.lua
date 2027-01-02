-- Alphabet and keyboard mapping only. The vocabulary never leaves the server.
local A={common={'а','б','в','г','д','з','и','к','л','м','н','о','п','р','с','т','у'}}
local low='абвгдеёжзийклмнопрстуфхцчшщъыьэюя'
local high='АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ'
local glyph='[\194-\244][\128-\191]*'
local lower,upper,layout,skip={},{},{},{['ь']=true,['ъ']=true,['ы']=true,['й']=true}
local function pair(from,to,t)
    local nextGlyph=to:gmatch(glyph)
    for c in from:gmatch(glyph) do t[c]=nextGlyph() end
end
pair(high,low,lower)
pair(low,high,upper)
pair(low,low,lower)
lower['ё'],lower['Ё']='е','е'
local function rows(keys,letters)
    local nextGlyph=letters:gmatch(glyph)
    for key in keys:gmatch('.') do
        local c=nextGlyph()
        layout[key],layout[key:upper()]=c,upper[c]
    end
end
rows("`qwertyuiop[]asdfghjkl;'zxcvbnm,.",'ёйцукенгшщзхъфывапролджэячсмитьбю')
rows('~{}:"<>','ЁХЪЖЭБЮ')
function A.Layout(raw,latin)
    -- Native Russian text and mixed-script pastes must not translate
    -- punctuation at the end of a Russian word into an extra letter.
    if not latin and raw:find(glyph) and not raw:find('[a-zA-Z]') then return raw end
    return (raw:gsub('[!-~]',layout))
end
function A.Upper(word) return (word:gsub(glyph,upper)) end
function A.Length(raw)
    local _,n=raw:gsub('[%z\1-\127\194-\244]','')
    return n
end
function A.Normalize(raw)
    if not raw or #raw>160 then return end
    raw=raw:match('^%s*(.-)%s*$')
    local letters,n={},0
    for c in raw:gmatch(glyph) do
        local l=lower[c]
        if not l or n==32 then return end
        n=n+1
        letters[n]=l
    end
    -- Each valid Russian code point has exactly two UTF-8 bytes. Also
    -- rejects ASCII, invalid leading bytes and stray continuation bytes.
    if #raw~=2*n or n==0 or n==1 and letters[1]~='я' then return end
    return table.concat(letters)
end
local firstTwo='^('..glyph..')('..glyph..')'
function A.Head(word)
    local first,second=word:match(firstTwo)
    if not second then return word:match(glyph) end
    return first,first..second
end
function A.Tail(word)
    local prev,last,two
    for ch in word:gmatch(glyph) do
        if not skip[ch] then
            last=ch
            two=prev and not skip[prev] and prev..ch or nil
        end
        prev=ch
    end
    return last,two
end
return A
