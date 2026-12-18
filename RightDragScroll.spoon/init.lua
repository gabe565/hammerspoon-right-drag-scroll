--- === RightDragScroll ===
---
--- Scroll when right mouse button is dragged. Useful with trackball mice, but works with anything.
---
--- https://github.com/gabe565/hammerspoon-right-drag-scroll

local obj = {}
obj.__index = obj

-- Metadata
obj.name = "RightDragScroll"
obj.version = "0.1"
obj.author = "gabe565"
obj.homepage = "https://github.com/gabe565/hammerspoon-right-drag-scroll"
obj.license = 'MIT - https://opensource.org/licenses/MIT'

-- RightDragScroll.scrollDistTolerance
-- Variable
-- Maximum scroll distance that will trigger a right click
obj.scrollDistTolerance = 20

--- RightDragScroll.scrollDurationTolerance
--- Variable
--- Maximum fractional seconds where a scroll will trigger a right click
obj.scrollDurationTolerance = 0.2

--- RightDragScroll.scrollResumeTolerance
--- Variable
--- Maximum fractional seconds between the end of a scroll and the next press for that press to continue scrolling instead of right clicking
obj.scrollResumeTolerance = 0.1

--- RightDragScroll.scrollMultiplierX
--- Variable
--- Horizontal natural scroll multiplier
obj.scrollMultiplierX = 6

--- RightDragScroll.scrollMultiplierY
--- Variable
--- Vertical natural scroll multiplier
obj.scrollMultiplierY = 6

--- RightDragScroll.smoothFactor
--- Variable
--- Adjust this value (0 to 1) to control the smoothing effect
obj.smoothFactor = 0.5

--- RightDragScroll.disabledApps
--- Variable
--- List of application bundle IDs or names that should disable the spoon when focused
obj.disabledApps = {}

--- RightDragScroll.disabledWindowTitlePatterns
--- Variable
--- List of Lua patterns; if the focused window title matches any pattern, the spoon is disabled
obj.disabledWindowTitlePatterns = {}

obj.scrollDistX = 0
obj.scrollDistY = 0
obj.pressedAt = 0
obj.scrollReleasedAt = nil
obj.resumedScroll = false
obj.paused = false

-- Marks right click events posted by this spoon so its own event taps can ignore them
obj.eventMarker = 0x52445343

function obj.isOwnEvent(e)
  return e:getProperty(hs.eventtap.event.properties["eventSourceUserData"]) == obj.eventMarker
end

function obj.rightClick(location)
  local types = hs.eventtap.event.types
  local userData = hs.eventtap.event.properties["eventSourceUserData"]
  hs.eventtap.event.newMouseEvent(types["rightMouseDown"], location):setProperty(userData, obj.eventMarker):post()
  hs.timer.usleep(200000)
  hs.eventtap.event.newMouseEvent(types["rightMouseUp"], location):setProperty(userData, obj.eventMarker):post()
end

function obj.rightMouseDownCb(e)
  if obj.isOwnEvent(e) then
    return false
  end
  obj.scrollDistX = 0
  obj.scrollDistY = 0
  obj.pressedAt = e:timestamp()
  obj.resumedScroll = obj.scrollReleasedAt ~= nil and (obj.pressedAt - obj.scrollReleasedAt) / 1e9 < obj.scrollResumeTolerance
  return true
end

function obj.rightMouseUpCb(e)
  if obj.isOwnEvent(e) then
    return false
  end
  if not obj.resumedScroll and obj.scrollDistX < obj.scrollDistTolerance and obj.scrollDistY < obj.scrollDistTolerance and (e:timestamp() - obj.pressedAt) / 1e9 < obj.scrollDurationTolerance then
    obj.scrollReleasedAt = nil
    obj.rightClick(e:location())
    return true
  end
  obj.scrollReleasedAt = e:timestamp()
  return false
end

function obj.rightMouseDraggedCb(e)
  hs.mouse.absolutePosition(hs.mouse.absolutePosition())

  local dx = e:getProperty(hs.eventtap.event.properties["mouseEventDeltaX"]) * obj.scrollMultiplierX * obj.smoothFactor
  local dy = e:getProperty(hs.eventtap.event.properties["mouseEventDeltaY"]) * obj.scrollMultiplierY * obj.smoothFactor
  if dx == 0 and dy == 0 then
    return true
  end

  local scroll = hs.eventtap.event.newScrollEvent({dx, dy}, {}, "pixel")
  scroll:setFlags(e:getFlags())

  obj.scrollDistX = obj.scrollDistX + hs.math.abs(dx)
  obj.scrollDistY = obj.scrollDistY + hs.math.abs(dy)

  return true, {scroll}
end

function obj:isDisabledApp(app)
  if not app then
    return false
  end

  if self.disabledAppsSet then
    local bundleId = (app:bundleID() or ''):lower()
    local appName = (app:name() or ''):lower()

    if self.disabledAppsSet[bundleId] or self.disabledAppsSet[appName] then
      return true
    end
  end

  if self.disabledWindowTitlePatterns then
    local win = app:focusedWindow()
    local title = win and win:title()

    if title then
      for _, pattern in ipairs(self.disabledWindowTitlePatterns) do
        if type(pattern) == "string" and title:match(pattern) then
          return true
        end
      end
    end
  end

  return false
end

function obj:updateDisabledApp(app)
  if self:isDisabledApp(app) then
    self:pause()
  else
    self:resume()
  end
end

function obj:init()
  self.rightMouseDownTap = hs.eventtap.new({hs.eventtap.event.types.rightMouseDown}, self.rightMouseDownCb)
  self.rightMouseUpTap = hs.eventtap.new({hs.eventtap.event.types.rightMouseUp}, self.rightMouseUpCb)
  self.rightMouseDragged = hs.eventtap.new({hs.eventtap.event.types.rightMouseDragged}, self.rightMouseDraggedCb)
  self.appWatcher = hs.application.watcher.new(function(_, event, app)
    if event == hs.application.watcher.activated then
      self:updateDisabledApp(app)
    end
  end)

  -- Eager-load the modules
  hs.mouse.absolutePosition()
  hs.math.abs(0)
end

--- RightDragScroll:start()
--- Method
--- Starts event traps
---
--- Parameters:
---  * None
---
--- Returns:
---  * The RightDragScroll object
function obj:start()
  self.disabledAppsSet = {}
  for _, app in ipairs(self.disabledApps) do
    if type(app) == "string" then
      self.disabledAppsSet[app:lower()] = true
    end
  end

  self.paused = false
  self.rightMouseDownTap:start()
  self.rightMouseUpTap:start()
  self.rightMouseDragged:start()
  self:updateDisabledApp(hs.application.frontmostApplication())
  self.appWatcher:start()
  return self
end

--- RightDragScroll:stop()
--- Method
--- Stops event traps
---
--- Parameters:
---  * None
---
--- Returns:
---  * The RightDragScroll object
function obj:stop()
  self.paused = false
  self.rightMouseDownTap:stop()
  self.rightMouseUpTap:stop()
  self.rightMouseDragged:stop()
  self.appWatcher:stop()
  return self
end

--- RightDragScroll:resume()
--- Method
--- Resumes mouse event traps
---
--- Parameters:
---  * None
---
--- Returns:
---  * The RightDragScroll object
function obj:resume()
  if self.paused then
    self.paused = false
    self.rightMouseDownTap:start()
    self.rightMouseUpTap:start()
    self.rightMouseDragged:start()
  end
  return self
end

--- RightDragScroll:pause()
--- Method
--- Pauses mouse event traps
---
--- Parameters:
---  * None
---
--- Returns:
---  * The RightDragScroll object
function obj:pause()
  if not self.paused then
    self.paused = true
    self.rightMouseDownTap:stop()
    self.rightMouseUpTap:stop()
    self.rightMouseDragged:stop()
  end
  return self
end

return obj
