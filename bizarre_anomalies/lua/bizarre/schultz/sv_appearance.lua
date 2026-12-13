-- Only server-authored presets are accepted. Z-City owns bodygroups, skin,
-- accessories, CurAppearance and the subsequent ragdoll copy.
local S=BZ.Schultz
function S.Dress(s)
    local preset=S.Forms[s.form].appearance
    if not preset or not hg.Appearance or not hg.Appearance.ForceApplyAppearance then return end
    if not s.p.CurAppearance or not s.p.CurAppearance.AModel then return end
    s.originalAppearance=table.Copy(s.p.CurAppearance)
    hg.Appearance.ForceApplyAppearance(s.p,table.Copy(preset))
    s.appliedAppearance=s.p.CurAppearance
end
function S.Undress(s)
    if s.originalAppearance and S.Live(s.p) and s.p.CurAppearance==s.appliedAppearance then
        hg.Appearance.ForceApplyAppearance(s.p,s.originalAppearance)
    end
end
