-- content/tiles/wall.lua

return {
    id = "wall",
    name = "Wall", 
    colorKey = "wall", 
    draw_style = "fill", 
    texturePath = "content/tiles/wall.png",
    flags = {
        solid = true,
        height = 64,
        interactable = true,
        interactMessage = "A solid stone wall. It feels cold."
    }
}
