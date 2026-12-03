-- Test-only loader: use the addon's own manifest order, not a copied file list.
-- Call after creating SpokenEnv; History is initialized separately when needed.
return function()
    assert(SpokenEnv, "initialize SpokenEnv before loading geography")
    local manifest=assert(io.open("SoftSpoken/addon.xml","r"))
    local xml=manifest:read("*a");manifest:close()
    local loaded={}
    for file in string.gmatch(xml,'<Include%s+file="([^"]+)"%s*/>') do
        local path=string.gsub(file,"\\","/")
        if string.sub(path,1,10)=="Locations/" then
            assert(not loaded[path],"duplicate geography include: "..path)
            loaded[path]=true
            if path=="Locations/Registry.lua" then
                -- Registry consumes and clears the staging globals.
                local data,content=SpokenEnv.SoftSpokenLocationData,SpokenEnv.SoftSpokenLocationContentBindings
                assert(data and content,"missing registry inputs in addon manifest")
                dofile("SoftSpoken/"..path)
                local registry=assert(SpokenEnv.Locations)
                assert(registry:IsReady(),registry:GetError())
                return registry,data,content
            end
            dofile("SoftSpoken/"..path)
        end
    end
    error("Locations/Registry.lua not found in addon manifest")
end
