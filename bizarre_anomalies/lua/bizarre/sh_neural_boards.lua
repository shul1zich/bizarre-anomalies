local G=BZ.NeuralGames
function G.IsBoard(kind) return kind==9 or kind==12 end
-- Odd-sized territory board removes the structural equal-turn draw on a full field.
function G.BoardSize(kind) return kind==9 and 4 or 5 end
function G.BoardCount(kind) return G.BoardSize(kind)^2 end
function G.BoardNeighbors(i,n)
    local t={}; if (i-1)%n>0 then t[#t+1]=i-1 end; if i%n>0 then t[#t+1]=i+1 end
    if i>n then t[#t+1]=i-n end; if i<=n*(n-1) then t[#t+1]=i+n end; return t
end
function G.BoardNew(kind,turn,now)
    local m={kind=kind,serial=1,turn=turn,deadline=now+(kind==9 and 5 or 1.6),cells={},mines={},placing=kind==9,moves=0}
    if kind==12 then m.cells[1]=1; m.cells[G.BoardCount(kind)]=2 end
    return m
end
function G.BoardLegal(m,role,i)
    if m.done or i<1 or i>G.BoardCount(m.kind) then return false end
    if m.placing then return not m.mines[role] end
    if role~=m.turn or m.cells[i] then return false end
    if m.kind==9 then return i~=m.mines[role] end
    for _,j in ipairs(G.BoardNeighbors(i,G.BoardSize(m.kind))) do if m.cells[j]==role then return true end end
    return false
end
function G.BoardChoices(m,role)
    local t={}; for i=1,G.BoardCount(m.kind) do if G.BoardLegal(m,role,i) then t[#t+1]=i end end; return t
end
function G.BoardFill(cells,role)
    local visited={}; local filled={}; local n=G.BoardSize(12)
    for i=1,n*n do
        if not cells[i] and not visited[i] then
            local region={i}; visited[i]=true; local enclosed=true; local k=1
            while k<=#region do
                local j=region[k]; k=k+1
                -- Board edges act as walls; an opposing cell still prevents enclosure.
                for _,q in ipairs(G.BoardNeighbors(j,n)) do
                    if cells[q]==3-role then enclosed=false
                    elseif not cells[q] and not visited[q] then visited[q]=true; region[#region+1]=q end
                end
            end
            if enclosed then for _,j in ipairs(region) do cells[j]=role; filled[#filled+1]=j end end
        end
    end
    return filled
end
function G.BoardFinish(m,loser)
    m.done=true; m.loser=loser or 0
    if m.kind==9 then return loser==1 and 0 or loser==2 and 100 or 50,loser==2 and 0 or loser==1 and 100 or 50 end
    local a,b=0,0; for _,v in pairs(m.cells) do if v==1 then a=a+1 elseif v==2 then b=b+1 end end
    local score=math.floor(100*a/math.max(1,a+b)+0.5); return score,100-score
end
function G.BoardMove(m,role,i,now)
    if not G.BoardLegal(m,role,i) then return false end
    if m.placing then
        m.mines[role]=i
        if m.mines[1] and m.mines[2] then
            m.serial=m.serial%63+1
            if m.mines[1]==m.mines[2] then m.mines={}; m.collision=true; m.deadline=now+5
            else m.placing=false; m.collision=false; m.deadline=now+1.6 end
        end
        return true
    end
    m.cells[i]=role; m.last=i; m.moves=m.moves+1; m.serial=m.serial%63+1
    if m.kind==9 and i==m.mines[3-role] then m.cells[i]=3; m.done=true; m.loser=role; return true end
    if m.kind==12 then G.BoardFill(m.cells,role) end
    m.turn=3-role; m.deadline=now+1.6
    if #G.BoardChoices(m,m.turn)==0 then m.turn=role end
    if #G.BoardChoices(m,m.turn)==0 then m.done=true end
    return true
end
