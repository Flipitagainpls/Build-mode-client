-- SERVICES

local Debris = game:GetService("Debris")
local replicatedStorage = game:GetService'ReplicatedStorage'
local userInputService = game:GetService'UserInputService'
local tweenService = game:GetService'TweenService'
local runService = game:GetService'RunService'

local communications = replicatedStorage.Communications

local getInventory = communications.RemoteFunctions.Get_Inventory
local deleteObject = communications.RemoteFunctions.DeleteObject

local localPlayer = game:GetService'Players'.LocalPlayer

-- UI SETUP

local playerGUI = localPlayer.PlayerGui

local buildModeInterface = playerGUI:WaitForChild'BuildMode'
local buildModeUserInterface = playerGUI:WaitForChild'BuildmodeUI'

local BuildmodeButton = buildModeInterface.Background.BuildMode.buildModeInterface
local BuildModeFolder = workspace:WaitForChild'BuildmodeFolder' 

local X = buildModeUserInterface.Frame.X
local EDM_BUTTON = buildModeUserInterface.ExitDeleteMode
local deleteButton = buildModeUserInterface.Frame.Delete

-- MODULAR SETUP

local Event = require(replicatedStorage.Modules.Events)
local Janitor = require(replicatedStorage.Modules.Janitor).new()

local UtilityModule = require(script['#MODULES'].BuildmodeUtilities)

local Mouse = localPlayer:GetMouse()

-- DICTIONARIES / ARRAYS

local placeCooldown = {}
local renderStep = {}

-- VALUE SETUPS

local Object = nil
local DeletingObject = nil
local buttonActivated = false
local Canplace = false
local Deleting = false
local StateCheck = false
local gridUnit = 3
local mouseMove

-- RETURNS THE BOOLEAN TO CHECK IF THE CHARACTER IS IN BUILD MODE OR NOT

function returnType()
    local Character = localPlayer.Character
    
    if not Character:GetAttribute'BuildMode' then
        Character:SetAttribute('BuildMode', true)
        
        return false
    else
        if Character:GetAttribute'BuildMode' == true then
            return true
        elseif Character:GetAttribute'BuildMode' == false then
            return false
        end
    end
end

-- GETS THE PROPORTIONS OF THE BUILD CANVAS

function CalcCanvas(canvas)
	local canvasSize = canvas.textplot.Size

	local back = Vector3.new(0, -1, 0)
	local top = Vector3.new(0, 0, -1)
	local right = Vector3.new(-1, 0, 0)

	local cf = canvas.textplot.CFrame * CFrame.fromMatrix(- back * canvasSize / 2, right, top, back)
	local size = Vector2.new((canvasSize * right).Magnitude, (canvasSize * top).Magnitude)

	return cf, size
end

-- PLACES AND GETS OBJECT DATA WITHIN THE PLOT CANVAS

function CalcPlacementCFrame(model, position, canvas)
	local cf, size = CalcCanvas(canvas)
	local rotation = UtilityModule:getRotation(model)

	local modelSize = CFrame.fromEulerAnglesYXZ(0, rotation, 0) * model.PrimaryPart.Size
	modelSize = Vector3.new(math.abs(modelSize.x), math.abs(modelSize.y), math.abs(modelSize.z))

	local lpos = cf:pointToObjectSpace(position);
	local size2 = (size - Vector2.new(modelSize.x, modelSize.z))/2

	local x = math.clamp(lpos.x, -size2.x, size2.x);
	local y = math.clamp(lpos.y, -size2.y, size2.y);
	
	local g = gridUnit
	if (g > 0) then
		x = math.sign(x)*((math.abs(x) - math.abs(x) % g) + (size2.x % g))
		y = math.sign(y)*((math.abs(y) - math.abs(y) % g) + (size2.y % g))
	end

	return cf * CFrame.new(x, y, -modelSize.y/2) * CFrame.Angles(-math.pi / 2, rotation, 0)
end

-- SIMPLE CHECK TO MAKE SURE THE ITEM IS NOT COLLIDING WITH ANOTHER 

function isColliding(model)
	local isColliding = false
	local touching = workspace:GetPartsInPart(model.PrimaryPart)

	for i = 1, #touching do
		if (not touching[i]:IsDescendantOf(model)) then
			isColliding = true
			break
		end
	end
	return isColliding
end

-- RAYCAST TO MAKE SURE THE ITEM STAYS STUCK TO THE NEAREST GROUND

function mouseRaycast()
	local camera = workspace.CurrentCamera
	local unitRay = camera:ViewportPointToRay(Mouse.X, Mouse.Y)
	local raycastParams = RaycastParams.new()

	raycastParams.FilterType = Enum.RaycastFilterType.Include
	raycastParams.FilterDescendantsInstances = {workspace.BuildmodeFolder:WaitForChild(localPlayer.Name)}
	local raycastResult = workspace:Raycast(unitRay.Origin, unitRay.Direction * 1000, raycastParams)

	if raycastResult then
		return raycastResult.Instance
	end
end

-- ACTIVATE THE ITEM SELECTION (HANDLES ALL THE PROPER CHECKS FOR THE ITEM ASWELL)

function activateItemSelection()
    local Character = localPlayer.Character
    local Scrolling = buildModeUserInterface.Frame.Scrolling

    if not (Character:GetAttribute'BuildMode' == true) then
        repeat task.wait() 
        until Character:GetAttribute'BuildMode' == true
    end
    
    if Character:GetAttribute'BuildMode' == true and not (Character:GetAttribute'ItemSelected' == true) then
        
        for index, Button in Scrolling:GetDescendants() do 
            if Button:IsA'TextButton' then

                
                Button.Activated:Connect(function()
                    if not buttonActivated then
                        buttonActivated = true
                        tweenService:Create(buildModeUserInterface.Frame, TweenInfo.new(0.1), {Position = UDim2.new(0.047, 0,0.989, 0)}):Play()

                        task.delay(0.1, function()
                            buildModeUserInterface.Frame.Visible = false
                        end)

                        local oldAsset : Model = replicatedStorage.BuildModeAssets:FindFirstChild(Button.Name)
                        local newAsset = oldAsset:Clone() :: Model
                        print(newAsset)

                        local characterFolder : Folder = workspace.BuildmodeFolder:FindFirstChild(localPlayer.Name)

                        if characterFolder then
                            Object = newAsset
                            Character:SetAttribute('ItemSelected', true)

                            for _, assetInstances in newAsset:GetChildren() do
                                if (assetInstances:IsA('BasePart') or assetInstances:IsA('UnionOperation')) and not (assetInstances:GetAttribute('CanTransluce') == false) then

                                    tweenService:Create(assetInstances, TweenInfo.new(1), {Transparency = 0.6}):Play()
                                end
                            end

                            newAsset.Parent = characterFolder
                            Mouse.TargetFilter = characterFolder

                            local raycastParams = RaycastParams.new()
                            raycastParams.FilterType = Enum.RaycastFilterType.Exclude
                            raycastParams.FilterDescendantsInstances = {
                                Character; characterFolder}

                            local ObjectDecendants = {} 

                            for i,objectParts in newAsset:GetChildren() do 
                                if objectParts:IsA("BasePart") or objectParts:IsA("UnionOperation") then 
                                    objectParts:SetAttribute('OldColor', objectParts.Color)
                                    table.insert(ObjectDecendants, objectParts) 
                                end 
                            end 
                            print(newAsset.Name)
                            coroutine.wrap(function(...)
                                table.insert(renderStep, runService.RenderStepped:Connect(function()

                                    local canvas 

                                    for _, plot in workspace.plots:GetChildren() do
                                        if (plot:IsA('Model')) and (plot:GetAttribute('Owner') == localPlayer.Name) then
                                            canvas = plot
                                        end
                                    end
                                    if canvas then
                                        newAsset:PivotTo(CalcPlacementCFrame(newAsset, Mouse.Hit.Position, canvas))
                                        if (newAsset.PrimaryPart.Position - localPlayer.Character.PrimaryPart.Position).Magnitude < 15 and not isColliding(newAsset) then 
                                            Canplace = true 
                                            for i, part in ObjectDecendants do 
                                                tweenService:Create(part, TweenInfo.new(0.1), {Color = part:GetAttribute('OldColor')}):Play() 
                                            end
                                        else
                                            Canplace = false 
                                            for i, part in ObjectDecendants do 
                                                tweenService:Create(part, TweenInfo.new(0.1), {Color = Color3.fromRGB(255, 52, 52)}):Play() 
                                            end
                                        end
                                    end
                                end))
                            end)()
                        end
                    end
                end)
                
            end
        end
    end
end

-- OPENS THE BUILD MODE FRAME

Event.BindToEvent(BuildmodeButton, 'MouseButton1Click', function()
    local _Waiting_ = playerGUI:WaitForChild'Waiting'
    local Frame = _Waiting_.Frame
    
    if not returnType() then
        
        Frame.Visible = true
        tweenService:Create(Frame, TweenInfo.new(0.1), {Size = UDim2.new(1, 0, 1, 0)}):Play()
        
        buildModeInterface.Background.Visible = false
        local character = localPlayer.Character
        
        coroutine.wrap(function(...)
            task.wait(1)
            
            buildModeUserInterface.Frame.Visible = true
            local oldTemplate = script['#ASSETS'].Template:Clone()
            local InventoryItems : Folder = localPlayer:FindFirstChild'InventoryItems'

            if InventoryItems then
                for _, Item in InventoryItems:GetChildren() do
                    local newTemplate = Janitor:Add(oldTemplate:Clone(), 'Destroy')
                    newTemplate.Parent = buildModeUserInterface.Frame.Scrolling

                    local Assets = replicatedStorage.BuildModeAssets
                    local ActualAsset = Assets:WaitForChild(Item.Name)
                    
                    if ActualAsset then
                        newTemplate.TextButton.ItemName.Text = ActualAsset.Name
                        newTemplate.TextButton.ItemPrice.Text = ActualAsset:GetAttribute'Price'
                        newTemplate.Name = ActualAsset.Name newTemplate.TextButton.Name = ActualAsset.Name
                        newTemplate:SetAttribute('Setby', localPlayer.Name)
                        localPlayer.Character:SetAttribute('BuildMode', true)
                        activateItemSelection()
                    end
                end
            else
                print'InventoryItems folder not found'
            end
        end)()
        
        Janitor:Add(task.delay(4, function()
            tweenService:Create(Frame, TweenInfo.new(0.1), {Size = UDim2.new(0, 1650,0, 0)}):Play()
            
            Janitor:Add(task.delay(0.1, function()
                Frame.Visible = false
            end))
        end))
    else
        
    end
end)

-- SIMPLE UI EFFECTS

Event.BindToEvent(BuildmodeButton, 'MouseEnter', function()
    
    tweenService:Create(BuildmodeButton.Parent,
        TweenInfo.new(0.1),
        {Position = UDim2.new(0.021, 0,-0.2, 0)}):Play()
end)

Event.BindToEvent(BuildmodeButton, 'MouseLeave', function()
    
    tweenService:Create(BuildmodeButton.Parent,
        TweenInfo.new(0.1),
        {Position = UDim2.new(0.021, 0,-0.15, 0)}):Play()
end)

Event.BindToEvent(X, 'MouseEnter', function()

    tweenService:Create(X,
        TweenInfo.new(0.1),
        {Size = UDim2.new(0, 63,0, 60)}):Play()
end)

Event.BindToEvent(X, 'MouseLeave', function()

    tweenService:Create(X,
        TweenInfo.new(0.1),
        {Size = UDim2.new(0, 56,0, 54)}):Play()
end)

Event.BindToEvent(deleteButton, 'MouseEnter', function()

    tweenService:Create(deleteButton,
        TweenInfo.new(0.1),
        {Size = UDim2.new(0, 63,0, 60)}):Play()
end)

Event.BindToEvent(deleteButton, 'MouseLeave', function()

    tweenService:Create(deleteButton,
        TweenInfo.new(0.1),
        {Size = UDim2.new(0, 56,0, 54)}):Play()
end)

Event.BindToEvent(EDM_BUTTON, 'MouseEnter', function()

    tweenService:Create(EDM_BUTTON,
        TweenInfo.new(0.1),
        {Size = UDim2.new(0, 63,0, 60)}):Play()
end)

Event.BindToEvent(EDM_BUTTON, 'MouseLeave', function()

    tweenService:Create(EDM_BUTTON,
        TweenInfo.new(0.1),
        {Size = UDim2.new(0, 56,0, 54)}):Play()
end)

EDM_BUTTON.Activated:Connect(function()
    local character = localPlayer.Character
    if character:GetAttribute('BuildMode') == true and localPlayer:GetAttribute('Deleting') == true then
        
        localPlayer:SetAttribute('Deleting', false)
        mouseMove:Disconnect() 
        Deleting = false
        StateCheck = false
        
        buildModeUserInterface.Frame.Visible = true
        tweenService:Create(buildModeUserInterface.Frame, TweenInfo.new(0.1), {Position = UDim2.new(0.045, 0,0.794, 0)}):Play()
        
        if DeletingObject and DeletingObject:GetAttribute('Setby') == localPlayer.Name then
            for _, v in DeletingObject:GetChildren() do
                if (v:IsA('BasePart') or v:IsA('UnionOperation')) and (v:GetAttribute('CanTransluce')) then
                    tweenService:Create(v, TweenInfo.new(0.1), {Transparency = 0}):Play()
                end
            end

            DeletingObject = nil
        end
        
        EDM_BUTTON.Visible = false
    end
end)

-- HANDLES THE CLOSING AND MAKING SURE NOTHING IS BUGGED

function pressClose()
    
    if buildModeUserInterface.Frame.Visible then
        local _Waiting_ = playerGUI:WaitForChild'Waiting'
        local Frame = _Waiting_.Frame
        
        Frame.Visible = true
        tweenService:Create(Frame, TweenInfo.new(0.1), {Size = UDim2.new(1, 0, 1, 0)}):Play()

        buildModeInterface.Background.Visible = true
        coroutine.wrap(function(...) task.wait(1) buildModeUserInterface.Frame.Visible = false end)()
        local character = localPlayer.Character
        
        coroutine.wrap(function(...)
            local dataSaving = getInventory:InvokeServer('saveData')
            if dataSaving then print'Saved new build' end
        end)()
        
        Janitor:Add(task.delay(4, function()
            
            coroutine.wrap(function(...)
                for _, uiObject in buildModeUserInterface:GetDescendants() do
                    if uiObject:IsA'Frame' and uiObject:GetAttribute'Setby' == localPlayer.Name then
                        print(uiObject) uiObject:Destroy()
                    end
                end
            end)()
            
            if Object then
                renderStep:Disconnect()
                Object:Destroy()
                Canplace = false
                Object = nil
                character:SetAttribute('ItemSelected', false)
            end
            
            local Character = localPlayer.Character
            Character:SetAttribute('BuildMode', false)
            
            tweenService:Create(Frame, TweenInfo.new(0.1), {Size = UDim2.new(0, 1650,0, 0)}):Play()

            Janitor:Add(task.delay(0.1, function()
                Frame.Visible = false
            end))
        end))
    end
end

-- HANDLES THE DELETING FUNCTION (JUST SETUP NO EXTRAS NOW)

function pressDelete()
    if localPlayer.Character:GetAttribute('BuildMode') == true then
        EDM_BUTTON.Visible = true
		mouseMove = Mouse.Move:Connect(mousemove)
        tweenService:Create(buildModeUserInterface.Frame, TweenInfo.new(0.1), {Position = UDim2.new(0.047, 0,0.989, 0)}):Play()
        localPlayer:SetAttribute('Deleting', true) StateCheck = true task.delay(0.1, function() buildModeUserInterface.Frame.Visible = false end)
    end
end

Event.BindToEvent(X, 'MouseButton1Click', pressClose)
Event.BindToEvent(deleteButton, 'MouseButton1Click', pressDelete)

Event.BindToEvent(userInputService, 'InputBegan', function(input, processed)
    local character = localPlayer.Character
    
    if Canplace and Object and character:GetAttribute'ItemSelected' == true
        and character:GetAttribute'BuildMode' == true then
        
        if input.KeyCode == Enum.KeyCode.R and not processed then
           UtilityModule.rotateSelectedObject(Object) 
        end
    end
end)

-- HANDLES OBJECT PLACING WHILE INTERACTING WITH THE SERVER

Event.BindToEvent(Mouse, 'Button1Down', function()
    if not placeCooldown[localPlayer] then

        local character = localPlayer.Character

        if Canplace and Object and character:GetAttribute'ItemSelected' == true
            and character:GetAttribute'BuildMode' == true and localPlayer:GetAttribute('Deleting') ~= true then

            local Success = getInventory:InvokeServer('PlaceObject', Object.Name, Object.PrimaryPart.CFrame)
			if Success then
				placeCooldown[localPlayer] = true

				coroutine.wrap(function(...)
					if buildModeUserInterface.Frame.Scrolling:FindFirstChild(Object.Name) then
						buildModeUserInterface.Frame.Scrolling[Object.Name]:Destroy()
					end
				end)()

                for i, v in renderStep do
                    v:Disconnect()
                end; renderStep = {}; 
                buttonActivated = false
                
				print(renderStep)
				buildModeUserInterface.Frame.Visible = true
                tweenService:Create(buildModeUserInterface.Frame, TweenInfo.new(0.1), {Position = UDim2.new(0.045, 0,0.794, 0)}):Play()
                Object:Destroy()
				Canplace = false
				Object = nil

				character:SetAttribute('ItemSelected', false)

				task.delay(2, function()

					placeCooldown[localPlayer] = nil
				end)
			end
        end
    end
    
    local character = localPlayer.Character
    
    if character:GetAttribute'BuildMode' == true and localPlayer:GetAttribute('Deleting') == true and Deleting and DeletingObject then
        
        local SaveObjectName = DeletingObject.Name
        local SaveAttribute = DeletingObject:GetAttribute('Price')
        buildModeUserInterface.Frame.Visible = true
        tweenService:Create(buildModeUserInterface.Frame, TweenInfo.new(0.1), {Position = UDim2.new(0.045, 0,0.794, 0)}):Play()
        
        local Success = deleteObject:InvokeServer(DeletingObject) if Success then
            local oldTemplate = script['#ASSETS'].Template
            local InventoryItems : Folder = localPlayer:FindFirstChild'InventoryItems'
            EDM_BUTTON.Visible = false
            localPlayer:SetAttribute('Deleting', false)
            mouseMove:Disconnect() 
            Deleting = false
            StateCheck = false

            if InventoryItems then
                local newTemplate = oldTemplate:Clone()
                newTemplate.Parent = buildModeUserInterface.Frame.Scrolling
                newTemplate.TextButton.ItemName.Text = SaveObjectName
                newTemplate.TextButton.ItemPrice.Text = SaveAttribute
                newTemplate.Name = SaveObjectName
                newTemplate.TextButton.Name = SaveObjectName
                newTemplate:SetAttribute('Setby', localPlayer.Name)
                activateItemSelection()
            else
                print'InventoryItems folder not found'
            end
        end
    end
end)

-- HANDLES OBJECT DRAGGING AND MAKING SURE THE OBJECT STAYS WITHIN BOUNDS / CALC CANVAS

function mousemove()
	if not (localPlayer:GetAttribute('Deleting') == true) then return end
	if not (localPlayer.Character:GetAttribute('BuildMode') == true) then return end

	local mousetar = mouseRaycast()
	local BuildModeFolder = workspace.BuildmodeFolder:FindFirstChild(localPlayer.Name)

	if BuildModeFolder then

		if mousetar and mousetar.Parent:IsA('Model') then
			local targetObject = mousetar.Parent

			if DeletingObject and DeletingObject ~= targetObject and DeletingObject:GetAttribute('Setby') == localPlayer.Name then

				for _, v in DeletingObject:GetChildren() do

					if (v:IsA('BasePart') or v:IsA('UnionOperation')) and (v:GetAttribute('CanTransluce')) then

						tweenService:Create(v, TweenInfo.new(0.1), {Transparency = 0}):Play()
					end
				end

				Deleting = false 
				DeletingObject = nil
			end

			if targetObject:GetAttribute('Setby') == localPlayer.Name then

				for _, v in targetObject:GetChildren() do

					if (v:IsA('BasePart') or v:IsA('UnionOperation')) and (v:GetAttribute('CanTransluce')) then

						tweenService:Create(v, TweenInfo.new(0.1), {Transparency = 0.6}):Play()
					end
				end

				Deleting = true 
				DeletingObject = targetObject
			end
		else
			if DeletingObject and DeletingObject:GetAttribute('Setby') == localPlayer.Name then

				for _, v in DeletingObject:GetChildren() do

					if (v:IsA('BasePart') or v:IsA('UnionOperation')) and (v:GetAttribute('CanTransluce')) then

						tweenService:Create(v, TweenInfo.new(0.1), {Transparency = 0}):Play()
					end
				end

				Deleting = false 
				DeletingObject = nil
			end
		end
	end
end

mouseMove = Mouse.Move:Connect(mousemove)

-- CLEANUPS

local Humanoid = localPlayer.Character.Humanoid :: Humanoid

Humanoid.Died:Connect(function()
    localPlayer.Character:SetAttribute('BuildMode', false)
    localPlayer:SetAttribute('Deleting', false)
    mouseMove:Disconnect() 
    Deleting = false
    StateCheck = false
    buildModeUserInterface.Frame.Visible = false
    tweenService:Create(buildModeUserInterface.Frame, TweenInfo.new(0.1), {Position = UDim2.new(0.045, 0,0.794, 0)}):Play()
end)
