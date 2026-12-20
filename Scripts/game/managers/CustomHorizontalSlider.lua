-- Original script by Axolot Games
-- Modification by Xrisofor

dofile( "$SURVIVAL_DATA/Scripts/util.lua" )

CustomHorizontalSlider = class( nil )

function CustomHorizontalSlider.setup( self, hostWidget, snapping, inverted, widgetNames )
	self.hostWidget = hostWidget
	widgetNames = widgetNames or {}
	self.widgets = {
		background = FindWidget( hostWidget, widgetNames.background or "Background" ),
		progress = FindWidget( hostWidget, widgetNames.progress or "Progress" ),
		handle = FindWidget( hostWidget, widgetNames.handle or "Handle" ),
	}

	self.inverted = inverted or false
	self.snapping = snapping or false

	self.range = 1
	self.sliderPosition = 1
	self.sliderStep = 1.0
	self.mouseDragOffset = 0
	self.dragged = false

	self.progressAnchorPos = { x = 0, y = 0 }
	if self.widgets.progress then
		self.progressAnchorPos.x = self.widgets.progress.x
		self.progressAnchorPos.y = self.widgets.progress.y
	end

	return self
end

function CustomHorizontalSlider.updateProgressBar( self )
	if self.widgets.progress then
		self.widgets.progress.x = math.floor( self.progressAnchorPos.x )
		self.widgets.progress.y = math.floor( self.progressAnchorPos.y )
		self.widgets.progress.width = math.floor( self.progressAnchorPos.x + self.widgets.handle.x + self.widgets.handle.width * 0.5 )
	end
end

function CustomHorizontalSlider.setSliderRange( self, range )
	assert( range > 1 )
	self.range = range

	self.sliderStep = ( self.hostWidget.width - self.widgets.handle.width ) / ( range - 1 )

	self.sliderPosition = min( self.sliderPosition, range )
	self.widgets.handle.x = round( self.sliderStep * ( self.sliderPosition - 1 ) )
	self:updateProgressBar()
end

function CustomHorizontalSlider.eventHandlePressed( self, jsonGui, left, buttonId )
	if buttonId == 0 then
		self.dragged = true
		local handleAbsLeft = jsonGui:getWidgetAbsolutePosition( self.widgets.handle.Name )
		self.mouseDragOffset = left - handleAbsLeft
	end
end

function CustomHorizontalSlider.clampPosition( self, position )
	local max = ( self.range - 1 ) * self.sliderStep
	return clamp( position, 0, max )
end

function CustomHorizontalSlider.eventHandleDrag( self, jsonGui, left, buttonId )
	if buttonId == 0 then
		local absBgLeft = jsonGui:getWidgetAbsolutePosition( self.hostWidget.Name )
		local sliderLocalMouse = left - absBgLeft - self.mouseDragOffset
		local clampedPos = self:clampPosition( sliderLocalMouse )
		self.widgets.handle.x = round( clampedPos )

		local calculatedPosition = round( clampedPos / self.sliderStep )
		if calculatedPosition + 1 ~= self.sliderPosition then
			self.sliderPosition = calculatedPosition + 1
		end

		self:updateProgressBar()
	end
end

function CustomHorizontalSlider.eventHandleReleased( self, jsonGui, left, buttonId )
	if buttonId == 0 then
		local absBgLeft = jsonGui:getWidgetAbsolutePosition( self.hostWidget.Name )
		local sliderLocalMouse = left - absBgLeft - self.mouseDragOffset
		local clampedPos = self:clampPosition( sliderLocalMouse )
		self.widgets.handle.x = round( clampedPos )

		local calculatedPosition = round( clampedPos / self.sliderStep )
		if calculatedPosition + 1 ~= self.sliderPosition then
			self.sliderPosition = calculatedPosition + 1
		end

		if self.snapping then
			self.widgets.handle.x = round( calculatedPosition * self.sliderStep )
		end

		self.mouseDragOffset = 0
		self.dragged = false

		self:updateProgressBar()
	end
end

function CustomHorizontalSlider.setSliderPosition( self, position )
	position = clamp( position, 1, self.range )
	self.sliderPosition = position

	if not self.dragged then
		self.widgets.handle.x = round( ( self.sliderPosition - 1 ) * self.sliderStep )
		self:updateProgressBar()
	end
end

function CustomHorizontalSlider.getSliderPosition( self )
	return self.sliderPosition
end
