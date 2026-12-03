-- M2: actual MapCompat and MapHover, with no native overlay artwork.
-- Synthetic client API responses; does not claim to reproduce a live client hit.
local function eq(actual,expected,label)
    assert(actual==expected,(label or "Assertion")..": expected "..tostring(expected)..", got "..tostring(actual))
end

local nativeName, visibleName, preciseName, poiName
local zone, mapVisible, overPanel = 1, true, false
local settings={showMapPanel=true,compendiumUnlockUndiscovered=true}
local found={}
local P="SoftSpoken/Modules/Places/"
SpokenEnv=setmetatable({}, {__index=_G})
dofile("SoftSpoken/Locations/Data.lua")
dofile("SoftSpoken/Locations/Registry.lua")
assert(SpokenEnv.Locations:IsReady())
local overlayCalls, clicks = 0, 0
SSZLore={
    zones={[1429]={name="Elwynn Forest"}},
    subzones={[1429]={
        ["northshire abbey"]={name="Northshire Abbey"},
        ["northshire valley"]={name="Northshire Valley"},
    }},
}
SpokenCompendium={CITY_IN={},Tab=function() return true end}
dofile(P.."Runtime.lua")
SpokenPlacesRuntime.db={profile=settings}
dofile(P.."Settings.lua")
dofile(P.."UI/LoreWindow.lua")
WorldMapFrame={IsShown=function() return mapVisible end}
WorldMapButton={}
WorldMapFrameAreaLabel={GetText=function() return visibleName end}
GetCurrentMapContinent=function() return 2 end
GetCurrentMapZone=function() return zone end
GetMapZones=function() return "Elwynn Forest" end
GetMapInfo=function() return "Elwynn" end
UpdateMapHighlight=function() return nativeName end
MapUtil={FindBestAreaNameAtMouse=function() return preciseName end}
C_Map={GetMapOverlays=function() overlayCalls=overlayCalls+1;return {} end}
GetNumMapLandmarks=function() return poiName and 1 or 0 end
getglobal=function(name)
    if name=="WorldMapFramePOI1" and poiName then
        return {name=poiName,IsShown=function() return true end,IsMouseOver=function() return true end}
    end
end
CreateFrame=function() return {SetScript=function() end} end
SSZMapPanel={
    GetPanel=function() return {IsShown=function() return true end,IsMouseOver=function() return overPanel end} end,
    SelectSubzone=function(id,key)
        eq(id,1429,"click map")
        eq(key,"northshire abbey","click target")
        clicks=clicks+1
        return not SSZLoreWindow.IsLocked(id,key)
    end,
}
SpokenPlacesBridge={
    IsFound=function(_,id,key)
        eq(id,1429,"lock map")
        assert(SSZLore.subzones[id][key],"lock target is real lore")
        return found[key]==true
    end,
    MarkFound=function() error("hover must not write discovery") end,
}

dofile(P.."UI/MapCompat.lua")
dofile(P.."UI/SubzoneClick.lua")
dofile(P.."UI/MapHover.lua")
local compat,hover,click=SSZMapCompat,SSZMapHover,SSZSubzoneClick
local function expect(name,method,label)
    local kind,key,source=compat.ResolveAt(1429,.5,.5)
    eq(kind,"subzone",label.." kind")
    eq(key,"northshire abbey",label.." key")
    eq(source,method,label.." method")
    local item=assert(hover.Resolve(.5,.5),label.." tooltip target missing")
    eq(item.name,name,label.." tooltip title")
    eq(item.parent,"Elwynn Forest",label.." tooltip parent")
end

-- Native names and confirmed visible titles require no overlay APIs.
nativeName="Northshire Abbey"
C_Map=nil
expect("Northshire Abbey","native","native name without ClassicAPI map art")
visibleName="Northshire Abbey"
WorldMapFrame.areaName=visibleName
nativeName="Northshire Valley"
expect("Northshire Abbey","visible-title","confirmed specific title above broader region")
visibleName=nil; WorldMapFrame.areaName=nil
nativeName="Northshire Valley"
poiName="Northshire Abbey"
expect("Northshire Abbey","poi","POI without artwork")
poiName=nil
nativeName="Elwynn Forest"; preciseName="Northshire Abbey"
expect("Northshire Abbey","precise","precise name fallback without artwork")

-- A known name wins even when nearby artwork is unavailable.
C_Map={GetMapOverlays=function() overlayCalls=overlayCalls+1;return {} end}
nativeName="Northshire Abbey"; preciseName=nil
expect("Northshire Abbey","native","native name with empty overlay list")
eq(overlayCalls,0,"named resolution must not request overlays")
eq(compat.AreaAt(1429,.5,.5,"northshire abbey"),nil,"no matching highlight artwork")
eq(overlayCalls,1,"art lookup is independent")
eq(click.HandleClick(.5,.5),true,"same native name is clickable")
eq(clicks,1,"only explicit click selects the reader")

-- Reject stale unconfirmed labels and distinct unmapped names.
visibleName="Northshire Abbey"; WorldMapFrame.areaName="Elwynn Forest"
nativeName="Northshire Valley"
local item=assert(hover.Resolve(.5,.5))
eq(item.id,"northshire valley","stale unconfirmed label must not win")
nativeName="Unmapped Landmark"
local kind,key,method=compat.ResolveAt(1429,.5,.5)
eq(kind,nil,"unmapped native location")
eq(method,"native-unmapped","do not substitute neighboring artwork")
eq(hover.Resolve(.5,.5),nil,"unmapped native tooltip")
poiName="Unmapped POI"; nativeName="Northshire Abbey"
eq(hover.Resolve(.5,.5),nil,"unmapped POI must not select underlying location")
poiName=nil; visibleName=nil; WorldMapFrame.areaName=nil
settings.compendiumUnlockUndiscovered=false
eq(hover.Resolve(.5,.5),nil,"reader lock blocks tooltip")
found["northshire abbey"]=true
expect("Northshire Abbey","native","actual discovery permits tooltip")
found["northshire abbey"]=nil
settings.compendiumUnlockUndiscovered=true
expect("Northshire Abbey","native","reader unlock permits tooltip")
eq(next(found),nil,"hover must not record discovery")
overPanel=true
eq(hover.Resolve(.5,.5),nil,"hover over reader")
overPanel=false; zone=0
eq(hover.Resolve(.5,.5),nil,"continent map")
eq(clicks,1,"hover never selects reader")
-- The compact tooltip contains no lore description, including pending text.
zone=1
GetCursorPosition=function() return 50,50 end
WorldMapButton.GetEffectiveScale=function() return 1 end
WorldMapButton.GetLeft=function() return 0 end
WorldMapButton.GetTop=function() return 100 end
WorldMapButton.GetWidth=function() return 100 end
WorldMapButton.GetHeight=function() return 100 end
local tip={lines={},shown=false}
function tip:Hide() self.shown=false end
function tip:SetOwner() end
function tip:SetText(s) self.lines={s} end
function tip:AddLine(s) self.lines[#self.lines+1]=s end
function tip:Show() self.shown=true end
function tip:IsShown() return self.shown end
CreateFrame=function(kind)
    eq(kind,"GameTooltip","tooltip kind")
    return tip
end
SSZLore.subzones[1429]["northshire abbey"].short="Description must not appear"
hover.Update()
eq(tip.shown,true,"tooltip rendered")
eq(table.concat(tip.lines,"|"),"Northshire Abbey|In Elwynn Forest|Click to read its story","compact tooltip lines")
settings.compendiumUnlockUndiscovered=false
hover.Update()
eq(tip.shown,false,"locking hides current tooltip")
print("PASS: named map locations resolve for hover and click independently of overlay artwork; reader locks and compact text verified")

-- G6.3/4: the very same hover/click resolver, with synthetic static positions.
-- The old test above must pass with static data absent.
dofile(P.."UI/StaticPOI.lua")
local registry=SpokenEnv.Locations
local abbey=assert(registry:ResolveLegacyPlace(1429,"northshire abbey"))
local valley=assert(registry:ResolveLegacyPlace(1429,"northshire valley"))
local rows={{kind="subzone",id="northshire abbey",location=abbey,x=.5,y=.5,poi=1}}
SpokenEnv.SSZMapPOIData={[1429]=rows}
local w,h,scale=1000,600,1
WorldMapButton.GetWidth=function() return w end
WorldMapButton.GetHeight=function() return h end
WorldMapButton.GetEffectiveScale=function() return scale end
settings.compendiumUnlockUndiscovered=true
nativeName="Elwynn Forest"; preciseName=nil; visibleName=nil; WorldMapFrame.areaName=nil
poiName=nil
expect("Northshire Abbey","static-poi","static fallback")
eq(click.HandleClick(.5,.5),true,"static click uses same target")
local count=clicks
eq(next(found),nil,"static hover/click never discover")

local function methodAt(x,y)
    local _,_,m=compat.ResolveAt(1429,x,y)
    return m
end
eq(methodAt(.511,.5),"static-poi","11 physical pixels horizontally")
eq(methodAt(.513,.5),nil,"13 physical pixels horizontally")
eq(methodAt(.5,.518),"static-poi","10.8 physical pixels vertically")
eq(methodAt(.5,.522),nil,"13.2 physical pixels vertically")
scale=2
eq(methodAt(.5055,.5),"static-poi","11 physical pixels after scale")
eq(methodAt(.5065,.5),nil,"13 physical pixels after scale")
scale=1
w=500; h=300
eq(methodAt(.522,.5),"static-poi","11 physical pixels after resize")
eq(methodAt(.526,.5),nil,"13 physical pixels after resize")
w=1000;h=600
-- Invalid frame or coordinates cannot resolve.
scale=0;eq(methodAt(.5,.5),nil,"invalid frame scale");scale=1
eq(methodAt(-.1,.5),nil,"outside map")
eq(methodAt(0/0,.5),nil,"nonfinite cursor")

-- Duplicate physical positions of one contextual key are harmless; near
-- competing keys must not be selected by iteration order.
rows[2]={kind="subzone",id="northshire abbey",location=abbey,x=.506,y=.5,poi=2}
eq(methodAt(.503,.5),"static-poi","same target multiple positions")
rows[3]={kind="subzone",id="northshire valley",location=valley,x=.516,y=.5,poi=3}
eq(methodAt(.511,.5),"static-poi-ambiguous","equal distance distinct targets")
eq(hover.Resolve(.511,.5),nil,"ambiguity no tooltip")
eq(click.HandleClick(.511,.5),false,"ambiguity no reader")
eq(methodAt(.507,.5),"static-poi","clearly closer target wins")
rows[3]=nil;rows[2]=nil
-- Native and overlay paths retain priority even at exact static center.
nativeName="Northshire Valley"
local k,id,source=compat.ResolveAt(1429,.5,.5)
eq(k,"subzone","native kind");eq(id,"northshire valley","native wins");eq(source,"native","native method")
nativeName="Unmapped Landmark";eq(methodAt(.5,.5),"native-unmapped","unknown native blocks static")
nativeName="Elwynn Forest";preciseName="Northshire Valley"
k,id,source=compat.ResolveAt(1429,.5,.5)
eq(id,"northshire valley","precise wins");eq(source,"precise","precise method")
preciseName="Unmapped Precise Landmark";eq(methodAt(.5,.5),"native-unmapped","unknown precise blocks static")
preciseName=nil
poiName="Northshire Valley"
k,id,source=compat.ResolveAt(1429,.5,.5)
eq(id,"northshire valley","native button wins");eq(source,"poi","native button method")
poiName="Unknown POI";eq(click.HandleClick(.5,.5),false,"unknown native button blocks click")
poiName=nil
C_Map.GetMapOverlays=function() return {{areaID=9,hitRect={left=.4,right=.6,top=.4,bottom=.6}}} end
compat.ClearOverlayCache()
k,id,source=compat.ResolveAt(1429,.5,.5)
eq(id,"northshire valley","owned overlay wins");eq(source,"overlay","overlay method")
C_Map.GetMapOverlays=function() return {} end
compat.ClearOverlayCache()

-- Reject stale bindings and unsupported scopes, with no fallback target.
rows[1].location="not_a_canonical_identity";eq(methodAt(.5,.5),nil,"retired target")
rows[1].location=valley;eq(methodAt(.5,.5),nil,"wrong canonical binding")
rows[1].location=abbey
local scope=registry.scope;registry.scope="other";eq(methodAt(.5,.5),nil,"wrong client scope");registry.scope=scope
settings.compendiumUnlockUndiscovered=false
eq(hover.Resolve(.5,.5),nil,"static lock hides hover")
eq(click.HandleClick(.5,.5),false,"static lock blocks click")
found["northshire abbey"]=true
expect("Northshire Abbey","static-poi","discovered static target")
found["northshire abbey"]=nil
settings.compendiumUnlockUndiscovered=true
click.MouseDown("LeftButton",.48,.5)
eq(click.MouseUp("LeftButton",.5,.5),false,"map drag does not select static target")
click.MouseDown("LeftButton",.5,.5)
eq(click.MouseUp("LeftButton",.5,.5),true,"stationary static click")
click.MouseDown("LeftButton",.5,.5);zone=0
eq(click.MouseUp("LeftButton",.5,.5),false,"map changed during click")
eq(hover.Resolve(.5,.5),nil,"no static hover on continent")
zone=1
settings.showMapPanel=false
eq(click.HandleClick(.5,.5),false,"disabled panel click")
eq(hover.Resolve(.5,.5),nil,"disabled panel hover")
settings.showMapPanel=true
Spoken={IsPartOn=function() return false end}
eq(methodAt(.5,.5),nil,"disabled Places static lookup")
eq(click.HandleClick(.5,.5),false,"disabled Places click")
eq(hover.Resolve(.5,.5),nil,"disabled Places hover")
Spoken=nil
eq(next(found),nil,"no static discovery writes")
print("PASS: G6 static POI scale, precedence, overlap, locks, drag, scope and shared hover/click")

-- C3: do not consult canonical identities or lore for distant/malformed rows.
local get=registry.Get
local distantReads=0
registry.Get=function(self,id)
    if id=="distant_test_identity" then distantReads=distantReads+1 end
    return get(self,id)
end
rows[2]={kind="subzone",id="distant",location="distant_test_identity",x=.9,y=.9}
rows[3]={kind="subzone",id="distant",location="distant_test_identity",x=0/0,y=.5}
rows[4]={kind="subzone",id="distant",location="distant_test_identity",x=-.1,y=.5}
rows[5]=false
eq(methodAt(.5,.5),"static-poi","nearby valid target")
eq(distantReads,0,"distance and coordinate guards before registry access")
rows[2].x=.505;rows[2].y=.5
eq(methodAt(.5,.5),"static-poi","unknown nearby identity excluded")
eq(distantReads,1,"nearby candidate checked")
for i=2,5 do rows[i]=nil end
registry.Get=get

-- C4: native buttons drive all three consumers, even with other ground art.
CreateFrame=function() return {SetScript=function() end} end
WorldMapDetailFrame={}
dofile(P.."UI/MapHighlight.lua")
local highlight=SSZMapHighlight
local valleyArt={areaID=9,hitRect={left=.4,right=.6,top=.4,bottom=.6},tiles={{file="Valley1.blp"}}}
local abbeyArt={areaID=24,hitRect={left=.4,right=.6,top=.4,bottom=.6},tiles={{file="Abbey1.blp"}}}
local art={valleyArt}
C_Map.GetMapOverlays=function() return art end
compat.ClearOverlayCache()
nativeName="Northshire Valley";poiName="Northshire Abbey"
expect("Northshire Abbey","poi","shared button context")
eq(click.HandleClick(.5,.5),true,"button selects reader")
eq(highlight.Target(.5,.5),nil,"no neighboring highlight")
art={valleyArt,abbeyArt};compat.ClearOverlayCache()
eq(highlight.Target(.5,.5),abbeyArt,"button owns highlighted art")
settings.compendiumUnlockUndiscovered=false
eq(hover.Resolve(.5,.5),nil,"locked button hover")
eq(click.HandleClick(.5,.5),false,"locked button click")
eq(highlight.Target(.5,.5),nil,"locked button highlight")
settings.compendiumUnlockUndiscovered=true
poiName="Unknown POI"
eq(hover.Resolve(.5,.5),nil,"unknown button hover")
eq(click.HandleClick(.5,.5),false,"unknown button click")
eq(highlight.Target(.5,.5),nil,"unknown button highlight")
eq(click.HandleClick(.5,.5,"Northshire Abbey"),true,"explicit event wins")
poiName=nil

-- C5: a single displayed-map lookup; preserve mouse-down map identity.
local display=compat.GetDisplayedMapID
local reads=0
compat.GetDisplayedMapID=function() reads=reads+1;return display() end
local function once(fn,label)
    reads=0
    local result=fn()
    eq(reads,1,label.." map reads")
    return result
end
nativeName="Northshire Abbey"
eq(once(function() return hover.Resolve(.5,.5).id end,"hover"),"northshire abbey")
eq(once(function() return click.HandleClick(.5,.5) end,"click"),true)
eq(once(function() return highlight.Target(.5,.5) end,"highlight"),abbeyArt)
click.MouseDown("LeftButton",.5,.5)
eq(once(function() return click.MouseUp("LeftButton",.5,.5) end,"mouse up"),true)
click.MouseDown("LeftButton",.5,.5)
reads=0
eq(click.MouseUp("LeftButton",.48,.5),false,"drag rejected")
eq(reads,0,"drag does not query map")
click.MouseDown("LeftButton",.5,.5)
compat.GetDisplayedMapID=function() reads=reads+1;return 1420,"Tirisfal Glades",2,1 end
eq(once(function() return click.MouseUp("LeftButton",.5,.5) end,"changed map"),false)
eq(once(function() return compat.ResolveAt(1429,.5,.5) end,"stale map"),nil)
compat.GetDisplayedMapID=display
nativeName="Elwynn Forest";preciseName="Northshire Abbey"
local _,_,m,_,mid=compat.ResolveAt(nil,.5,.5)
eq(m,"precise");eq(mid,1429)
preciseName=nil
art={};compat.ClearOverlayCache()
_,_,m,_,mid=compat.ResolveAt(nil,.5,.5)
eq(m,"static-poi");eq(mid,1429)
art={abbeyArt};compat.ClearOverlayCache()
_,_,m,_,mid=compat.ResolveAt(nil,.5,.5)
eq(m,"overlay");eq(mid,1429)
Spoken={IsPartOn=function() return false end}
eq(highlight.Target(.5,.5),nil,"disabled Places highlight")
Spoken=nil
eq(next(found),nil,"no discovery writes")
print("PASS: C3-C5 canonical distance-first validation, shared POI context and map reads")
