return {
    PlayLoveInk = {
        description = "Starts a LoveInk story narrative.",
        consumes = {"story_id"},
        system = "StorySystem",
        execute = function(entityId, ctx, args)
            local attrs = entityId and ctx.registry.get(entityId, "Attributes")
            local storyId = (args and (args.story_id or args[1] or args.arg)) or (attrs and attrs.story_id)
            if storyId then
                require('engine.narrative.story_manager').startStory(storyId)
            end
        end
    },
    PlaySound = {
        description = "Plays a sound effect by Attributes.sound_id or token argument.",
        consumes = {},
        system = "AudioSystem",
        execute = function(entityId, ctx, args)
            local attrs = entityId and ctx.registry.get(entityId, "Attributes")
            local soundId = (args and (args.sound_id or args[1] or args.arg)) or (attrs and attrs.sound_id)
            if soundId and ctx.audio then
                ctx.audio.playSFX(soundId)
            end
        end
    },
    ReplaceComposite = {
        description = "Mutates an entity into a new vocabulary bundle.",
        consumes = {},
        system = "TokenSystem",
        execute = function(entityId, ctx, args)
            local attrs = entityId and ctx.registry.get(entityId, "Attributes")
            local target = (args and (args.composite or args[1] or args.arg)) or (attrs and attrs.composite)
            if target then
                if ctx.console and ctx.console.log then
                    ctx.console.log("Mutating entity " .. tostring(entityId) .. " -> " .. tostring(target), {0.8, 0.2, 0.8})
                end
                require('engine.core.factory').applyComposite(entityId, target)
            end
        end
    },
    TriggerOnInteract = {
        description = "Fired when the player presses the interact key near the entity.",
        consumes = {},
        system = "InteractionSystem"
    },
    TriggerOnHoverEnter = {
        description = "Fired exactly once when the mouse enters the entity bounds.",
        consumes = {},
        system = "HoverSystem"
    },
    TriggerOnHoverExit = {
        description = "Fired exactly once when the mouse leaves the entity bounds.",
        consumes = {},
        system = "HoverSystem"
    },
    TriggerOnClick = {
        description = "Fired when the entity is left-clicked while hovered.",
        consumes = {},
        system = "InputSystem"
    }
}
