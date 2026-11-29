local Validator = {}

local function resolveReactionToken(tokens, reactionToken)
    if type(reactionToken) == "table" then
        return reactionToken.token or reactionToken[1], reactionToken
    elseif type(reactionToken) == "string" then
        if tokens[reactionToken] then
            return reactionToken, nil
        end
        local prefix, suffix = reactionToken:match("^([^_]+)_(.+)$")
        if prefix and tokens[prefix] then
            return prefix, { suffix, arg = suffix }
        end
        return reactionToken, nil
    end
    return nil, nil
end

local function validateComposites(scopeName, tokens, composites)
    if not composites then return true end
    for compName, compData in pairs(composites) do
        if compData.Reactions then
            for _, reactions in pairs(compData.Reactions) do
                for _, reactionToken in ipairs(reactions) do
                    local tName, args = resolveReactionToken(tokens, reactionToken)
                    local tokenDef = tName and tokens[tName]
                    if not tokenDef then
                        error("Validation Error (" .. scopeName .. "): Composite '" .. compName .. "' references undefined token '" .. tostring(tName or reactionToken) .. "'.")
                    end

                    if tokenDef.consumes then
                        for _, reqAttr in ipairs(tokenDef.consumes) do
                            local hasAttr = compData.Attributes and compData.Attributes[reqAttr] ~= nil
                            local hasArg  = args and args[reqAttr] ~= nil
                            if not hasAttr and not hasArg then
                                error("Validation Error (" .. scopeName .. "): Composite '" .. compName .. "' uses token '" .. tName .. "' but is missing required attribute '" .. reqAttr .. "'.")
                            end
                        end
                    end
                end
            end
        end
    end
    return true
end

function Validator.validate(presetName, preset)
    if not preset.Tokens then
        error("Validation Error: Preset '" .. presetName .. "' must define a 'Tokens' dictionary.")
    end
    return validateComposites(presetName, preset.Tokens, preset.Composites)
end

function Validator.validatePlugin(plugin, tokenPool)
    if type(plugin) ~= "table" or not plugin.composites then
        return true
    end
    local mergedTokens = {}
    if tokenPool then
        for k, v in pairs(tokenPool) do mergedTokens[k] = v end
    end
    if plugin.tokens then
        for k, v in pairs(plugin.tokens) do mergedTokens[k] = v end
    end
    return pcall(validateComposites, "plugin:" .. tostring(plugin.id), mergedTokens, plugin.composites)
end

return Validator
