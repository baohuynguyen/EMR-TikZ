-- Semi-automatic EMR layout for LuaLaTeX. All geometry is in millimetres.
-- Each picture gets its own graph. Labels remain unexpanded until TikZ draws them.
local M = {}
local function check(ok, message)
  if not ok then error(message, 0) end
  return ok
end

local function words(s)
  local t = {}
  for word in s:gmatch("%S+") do t[word] = true end
  return t
end
local control = words("controller inversion invcoupling invswitch invamplifier invadaptation strategy")
local physical = words("source accumulation conversion transducer coupling multicoupling switch amplifier adaptation")
local stacks = words("coupling multicoupling invcoupling")
local banks = words("switch invswitch")
local sides = words("left right top bottom lt lb rt rb lm rm")
local links = words("signal criterion tuning")
local units = {mm=1, cm=10, pt=25.4/72.27, bp=25.4/72, ["in"]=25.4}

local function trim(s) return (s:match("^%s*(.-)%s*$")) end
local function num(s, key)
  local n = tonumber(s)
  check(n and math.abs(n) < math.huge, "Invalid number for "..key)
  return n
end
local function length(s, key, coordinate)
  local value, unit = s:match("^%s*([%+%-]?[%d%.]+)%s*(%a*)%s*$")
  if unit == "" then unit = coordinate and "cm" or "mm" end
  check(units[unit], "Invalid length for "..key..": "..s)
  local n = num(value, key) * units[unit]
  check(coordinate or key:match("shift$") or n > 0, key.." must be positive")
  return n
end
local function mm(x)
  return string.format("%.6f", x):gsub("0+$",""):gsub("%.$","").."mm"
end
local function id(name)
  check(name:match("^[a-zA-Z][a-zA-Z0-9_]*$"), "Invalid identifier: "..name)
  return name
end

-- Balanced groups protect commas, semicolons and nested math inside captions.
local close = {["{"]="}", ["["]="]", ["("]=")"}
local function reader(s)
  local i = 1
  local function skip()
    i = s:find("%S", i) or #s+1
  end
  local function take(pattern, optional)
    skip()
    local a,b = s:find("^"..pattern, i)
    if not a then
      check(optional, "Expected "..pattern.." near "..s:sub(i,i+40))
      return nil
    end
    i = b+1
    return s:sub(a,b)
  end
  local function group(open, optional)
    if not take("%"..open, optional) then return nil end
    local start = i
    while i <= #s do
      local c = s:sub(i,i)
      if c == close[open] then
        i = i+1
        return trim(s:sub(start,i-2))
      elseif c == "\\" then
        i = i+2
      elseif c == "{" or (open ~= "{" and c == open) then
        group(c)
      else
        i = i+1
      end
    end
    error("Missing "..close[open].." after "..s:sub(start,start+30), 0)
  end
  return take, group
end

local function options(text, t)
  t = t or {}
  local take, group = reader(text or "")
  while true do
    local key = take("[a-zA-Z][a-zA-Z ]*", true)
    if not key then break end
    key = trim(key)
    check(not t[key], "Duplicate option: "..key)
    local v = "true"
    if take("=", true) then
      v = group("{", true) or trim(take("[^,]+"))
    end
    t[key] = v
    if not take(",", true) then break end
  end
  check(not take(".", true), "Invalid option list: "..(text or ""))
  return t
end

local function keys(t, allowed)
  local out = {}
  for k,v in pairs(t) do
    check(allowed[k], "Unsupported option: "..k)
    out[#out+1] = k.."="..(v:match("^[%w_.%-]+$") and v or "{"..v.."}")
  end
  if #out==0 then return "" end
  table.sort(out)
  return "["..table.concat(out,",").."]"
end
local function pop(t, k)
  local v = t[k]
  t[k] = nil
  return v
end

local directions = {left={-1,0},right={1,0},above={0,1},below={0,-1}}
local function relative_position(g,name,o,other)
  local result
  for key,vector in pairs(directions) do
    local value = pop(o,key)
    if value then
      check(not other and not result,"Conflicting placement options for "..name)
      local distance,ref = value:match("^(.-)%s+of%s+([%w_]+)$")
      ref = ref or value:match("^of%s+([%w_]+)$")
      check(ref,"Expected "..key.."=of NAME or "..key.."=9mm of NAME for "..name)
      local gap = distance and length(distance,key) or (vector[1]==0 and g.row or g.gap)
      result = {ref=id(ref),x=vector[1],y=vector[2],gap=gap}
    end
  end
  return result
end

local function block(g, kind, o, take, group)
  local name = id(group("("))
  check(not g.names[name], "Duplicate block: "..name)
  local at = take("at", true) and group("(")
  options(group("[", true), o)
  check(not (o["inverse of"] and o.under), "Choose inverse of or under for "..name)
  local parent = pop(o,"inverse of") or pop(o,"under")
  local b = {name=name, kind=kind, parent=parent, fixed=at, opt=o,
             relative=relative_position(g,name,o,at or parent), followers={},
             label=group("{", true), index=#g.list+1, incoming={}, outgoing={}}
  if at then
    local x,y = at:match("^([^,]+),([^,]+)$")
    check(x, "Expected at (x,y) for "..name)
    b.px, b.py = length(x,"x",true), length(y,"y",true)
  end
  b.dx = length(pop(o,"xshift") or "0","xshift")
  b.dy = length(pop(o,"yshift") or "0","yshift")
  b.plant = not control[kind] and not parent
  check(b.plant or parent or at or b.relative, name.." needs a placement or alignment target")
  local many = stacks[kind] or banks[kind]
  local n = num(o.branches or (many and 2 or 1), "branches")
  check((many or not o.branches) and n%1 == 0 and n >= (stacks[kind] and 2 or 1),
        "Invalid branch count for "..name)
  b.n = n
  local a = g.a * num(o.scale or 1,"scale")
  local w = ({source=2, accumulation=.5, coupling=5/3, invcoupling=1.25,
              invswitch=1.5+n/4})[kind] or 1
  if kind == "strategy" then w = num(o.length or 3,"length") end
  local h = stacks[kind] and (2*n+1)/3 or n
  check(a > 0 and w > 0, "Non-positive size for "..name)
  b.w = o.width and length(o.width,"width") or w*a
  b.h = o.height and length(o.height,"height") or h*a
  if o.width then o.width = mm(b.w) end
  if o.height then o.height = mm(b.h) end
  g.names[name], g.list[b.index] = b,b
end

-- Horizontal, control-row and branch clearances in mm. Keep in sync with Python.
local spacing = {small={12,8,12}, medium={16,13,14}, large={21,19,16}}
local function parse(settings, body)
  local s = options(settings)
  local g = {names={}, list={}, power={}, signal={}, sensors={}, taps={}}
  local export = pop(s,"export")
  if export then
    local name = export:gsub("%.tex$","")
    check(name:match("^[a-zA-Z0-9][a-zA-Z0-9_%-]*$") and export~="true" and export~="false",
          "Expected export=Figure-name with an optional .tex extension and no directory")
    g.export = name..".tex"
  end
  g.a = length(pop(s,"a") or "8mm","a")
  local gaps = check(spacing[pop(s,"spacing") or "small"],"Invalid spacing. Use small, medium or large.")
  g.fixedGap = s.gap~=nil
  g.gap = length(pop(s,"gap") or mm(gaps[1]),"gap")
  g.row = length(pop(s,"row gap") or mm(gaps[2]),"row gap")
  g.lane = length(pop(s,"branch gap") or mm(gaps[3]),"branch gap")
  s.a = mm(g.a)
  g.settings = keys(s,words("a b c font"))
  local take,group = reader(body)
  while true do
    while take("\\par%s+", true) do end
    local command = take("\\EMR[a-z]+", true)
    if not command then break end
    local kind = command:sub(5)
    local o = options(group("[",true))
    if control[kind] or physical[kind] then
      block(g,kind,o,take,group)
    elseif kind == "power" or links[kind] then
      local e = {kind=kind,opt=o,src=group("{"),dst=group("{"),label=group("{")}
      if kind == "power" then
        e.back = group("{")
        g.power[#g.power+1] = e
      else
        g.signal[#g.signal+1] = e
      end
    elseif kind == "sensor" then
      local tap = id(group("{"))
      check(not g.sensors[tap], "Duplicate sensor: "..tap)
      g.sensors[tap] = o
    else
      error("Unsupported declaration: "..command,0)
    end
    take(";")
  end
  check(not take(".",true), "Only EMR declarations are supported inside emrauto")
  return g
end

local function endpoint(g, ref)
  local name, branch = ref:match("^([%w_]+)%-(%d+)$")
  local b = check(g.names[name or ref], "Unknown element: "..ref)
  if branch then
    local i = tonumber(branch)
    check((stacks[b.kind] or banks[b.kind]) and i>=1 and i<=b.n, "Invalid branch: "..ref)
    return b,i
  end
  return b, stacks[b.kind] and 1 or 0
end
local function offset(b,i)
  if stacks[b.kind] then return b.h*(b.n+1-2*i)/(2*b.n+1) end
  if banks[b.kind] and i > 0 then return b.h*((b.n+1)/2-i)/b.n end
  return 0
end
local function place(b,x,y)
  b.x,b.y = (b.px or x)+b.dx, (b.py or y)+b.dy
  -- Relative children share the final, shifted center of their anchor.
  -- Gaps are measured between the resized layout boxes.
  for _,child in ipairs(b.followers) do
    local r = child.relative
    place(child,b.x+r.x*((b.w+child.w)/2+r.gap),b.y+r.y*((b.h+child.h)/2+r.gap))
  end
end

local function bind_placements(g)
  local function visit(b)
    if b.bound then return end
    check(not b.binding,"Circular alignment at "..b.name)
    b.binding = true
    local ref = b.relative and b.relative.ref or b.parent
    if ref then
      local anchor = check(g.names[ref],"Unknown alignment target "..ref.." for "..b.name)
      visit(anchor)
      if b.relative then table.insert(anchor.followers,b) end
    end
    b.bound = true
  end
  for _,b in ipairs(g.list) do visit(b) end
end

-- A power pair contributes just one precedence constraint. Feedback signals
-- never enter the graph used for column assignment.
local function layout(g)
  bind_placements(g)
  for _,e in ipairs(g.power) do
    e.a,e.i = endpoint(g,e.src)
    e.b,e.j = endpoint(g,e.dst)
    check(e.a.plant and e.b.plant, "Power pairs must connect physical elements")
    table.insert(e.a.outgoing,e)
    table.insert(e.b.incoming,e)
  end
  local function rank(b)
    if b.rank then return b.rank end
    check(not b.visiting, "Power cycle at "..b.name)
    b.visiting = true
    local r = 1
    for _,e in ipairs(b.incoming) do r = math.max(r,rank(e.a)+1) end
    b.rank = r
    return r
  end
  local columns,pending = {},{}
  for _,b in ipairs(g.list) do
    if b.plant and (not b.relative or #b.incoming+#b.outgoing>0) then
      local r = rank(b)
      columns[r] = columns[r] or {}
      table.insert(columns[r],b)
    elseif not b.relative then
      table.insert(pending,b)
    end
  end
  check(#g.list > 0, "Empty diagram")
  local right,bottom = 0,columns[1] and math.huge or 0
  for r,col in ipairs(columns) do
    local width,total = 0,(#col-1)*g.lane
    local clearance = g.gap
    for _,b in ipairs(col) do
      width,total = math.max(width,b.w),total+b.h
      b.orderY,b.orderI = -math.huge,math.huge
      for _,e in ipairs(b.incoming) do
        -- Reserve room for the 1.2-unit fan and its horizontal label.
        local fan = e.opt.route=="fan" or e.opt.fan=="true" or
          ((not e.opt.route or e.opt.route=="auto") and not e.opt.via and not e.opt.fan
           and (stacks[e.a.kind] or banks[e.a.kind]))
        if fan and not g.fixedGap then clearance = math.max(clearance,1.2*g.a+8) end
        if e.a.y > b.orderY or (e.a.y == b.orderY and e.i < b.orderI) then
          b.orderY,b.orderI = e.a.y,e.i
        end
      end
      if #b.incoming == 0 then
        for _,e in ipairs(b.outgoing) do b.orderI = math.min(b.orderI,e.j) end
      end
    end
    table.sort(col,function(a,b)
      if a.orderY ~= b.orderY then return a.orderY > b.orderY end
      if a.orderI ~= b.orderI then return a.orderI < b.orderI end
      return a.index < b.index
    end)
    local x,y = r == 1 and 0 or right+clearance+width/2,total/2
    right = -math.huge
    for _,b in ipairs(col) do
      local cy = y-b.h/2
      if #col == 1 and #b.incoming == 1 then
        local e = b.incoming[1]
        cy = e.a.y+offset(e.a,e.i)-offset(b,e.j)
      end
      -- A later anchor can replace a provisional power-column position.
      if not b.relative or not b.x then place(b,x,cy) end
      right = math.max(right,b.x+b.w/2)
      y = y-b.h-g.lane
    end
  end
  for _,b in ipairs(g.list) do
    if b.plant and b.y then bottom = math.min(bottom,b.y-b.h/2) end
  end

  -- Resolve a complete row before its children can claim the next one.
  while #pending > 0 do
    local row,later,height,top = {},{},0,bottom
    -- Finish available local controls before placing the strategy row.
    local localReady = false
    for _,b in ipairs(pending) do
      if b.kind~="strategy" and (not b.parent or g.names[b.parent].y) then
        localReady = true
        break
      end
    end
    for _,b in ipairs(pending) do
      local parent = g.names[b.parent]
      local ready = not parent or parent.y ~= nil
      if localReady and b.kind=="strategy" and not b.fixed then ready = false end
      if ready then
        b.x = (b.px or parent.x)+b.dx
        for _,other in ipairs(row) do
          if not b.fixed and not other.fixed and math.abs(b.x-other.x)<(b.w+other.w)/2 then
            ready = false
          end
        end
      end
      if ready then
        table.insert(row,b)
        if parent and not b.fixed then top = math.min(top,parent.y-parent.h/2) end
        height = math.max(height,b.h)
      else
        table.insert(later,b)
      end
    end
    check(#row > 0, "Circular alignment at "..pending[1].name)
    local y = top-g.row-height/2
    for _,b in ipairs(row) do
      place(b,b.px or g.names[b.parent].x,y)
      bottom = math.min(bottom,b.y-b.h/2)
    end
    pending = later
  end
  for i,a in ipairs(g.list) do
    for j=1,i-1 do
      local b = g.list[j]
      check(math.abs(b.x-a.x)+1e-5 >= (b.w+a.w)/2 or math.abs(b.y-a.y)+1e-5 >= (b.h+a.h)/2,
            "Overlapping blocks "..a.name.." and "..b.name)
    end
  end
end

-- Keep adjacent caption arrows apart without changing text or symbol sizes.
local function fit_legends(g)
  local captions = {}
  for _,b in ipairs(g.list) do
    if b.label and b.label~="" and b.kind~="source" and b.kind~="strategy" then
      captions[#captions+1] = b
    end
  end
  for _,b in ipairs(captions) do
    local pitch = math.huge
    for _,other in ipairs(captions) do
      if b~=other and math.abs(b.y+b.h/2-other.y-other.h/2)<1 then
        pitch = math.min(pitch,math.abs(b.x-other.x))
      end
    end
    if not b.opt.span and pitch>1.5 and pitch<3*g.a+1.5 then
      b.opt.span = string.format("%.5f",(pitch-1.5)/g.a)
    end
  end
end

local function port(g,ref)
  local name,side = ref:match("^(.+)%-([a-z]+)$")
  check(sides[side], "Invalid port: "..ref)
  local b = endpoint(g,name)
  if side == "lm" or side == "rm" then
    check(control[b.kind] or b.kind=="adaptation", "No middle port: "..ref)
  end
  return b,side=="top" or side=="bottom",side:sub(1,1)
end

local function power(g,e)
  local a,b,o = e.a,e.b,e.opt
  check(b.x-a.x > (a.w+b.w)/2, "Leave horizontal space from "..e.src.." to "..e.dst)
  local route = pop(o,"route") or "auto"
  check(route=="auto" or route=="straight" or route=="fan", "Unknown power route: "..route)
  local dy = a.y+offset(a,e.i)-b.y-offset(b,e.j)
  if route=="fan" or (route=="auto" and not o.fan and not o.via
      and (stacks[a.kind] or banks[a.kind]) and math.abs(dy)>.01) then
    o.fan = "true"
  end
  for _,prefix in ipairs({"","back "}) do
    local tap = o[prefix.."tap"]
    if tap then
      id(tap)
      check(not g.taps[tap] and not g.names[tap], "Duplicate tap: "..tap)
      g.taps[tap] = true
      local key = prefix.."tap pos"
      local p = num(o[key] or .25,key)
      check(p>0 and p<1, "Tap position must lie between zero and one")
      o[key] = tostring(p)
      o[prefix.."pos"] = o[prefix.."pos"] or (p<.5 and ".7" or ".3")
    end
  end
  if a.opt.model=="true" and b.opt.model=="true" then
    o.action,o.reaction = o.action or "emr/signal",o.reaction or "emr/signal"
  end
end

-- Bend outside both outlines. Prefer a nearby physical column for the riser.
local function outside_bend(g,a,b,direction)
  local edge = math.max(direction*a.x+a.w/2,direction*b.x+b.w/2)
  local clearance = math.max(a.h,b.h)/2
  local column
  for _,p in ipairs(g.list) do
    local x = direction*p.x
    if p.plant and x>=edge+clearance and x<=edge+5*clearance then
      column = math.min(column or x,x)
    end
  end
  return direction*(column or edge+clearance)
end

local function signal(g,e)
  local b,vertical,side = port(g,e.dst)
  local o = e.opt
  local via = o.via
  if g.taps[e.src] then
    via = via or (vertical and "-|" or "|-")
  else
    local a,fromVertical,origin = port(g,e.src)
    if not via and math.abs(vertical and a.x-b.x or a.y-b.y)>.01 then
      via = (not vertical and not fromVertical) and "dogleg" or (vertical and "-|" or "|-")
    end
    if via=="|-" and not o.via and a.kind=="strategy" and origin=="t" then
      local direction = side=="r" and 1 or -1
      local space = b.y-a.y-(a.h+b.h)/2
      if space>0 and direction*(a.x-b.x)<b.w/2+2 then
        local dx = outside_bend(g,a,b,direction)-a.x
        via = "-- ++(0mm,"..mm(space/2)..") -- ++("..mm(dx)..",0mm) |-"
        o.pos = o.pos or ".75"
      end
    end
    if via=="dogleg" then
      check(not vertical and not fromVertical,"Dogleg requires side ports")
      local x = (a.x+b.x)/2
      if origin==side then x = outside_bend(g,a,b,side=="r" and 1 or -1) end
      via = "-- ("..mm(x)..",0mm |- "..e.src..") |-"
      o.pos = o.pos or ".75"
    end
  end
  if via=="straight" then via=nil end
  o.via = via
  if e.kind=="criterion" and via=="|-" then
    o.pos,o.label = o.pos or ".75",o.label or "below"
  end
  if via then o.pos = o.pos or ".25" end
  if pop(o,"optional")=="true" then
    o.style = o.style and o.style..",emr/optional" or "emr/optional"
  end
  o.label = o.label or ((via=="|-" or (vertical and not via)) and "right" or "below")
end

local blockkeys = words("width height scale branches model eq symbol direction length span raise")
local signalkeys = words("via pos label style")
local powerkeys = words("fan via pos label style tap action reaction from to")
for _,key in ipairs({"back via","back pos","back label","tap pos","back tap","back tap pos","turn up","turn right"}) do
  powerkeys[key] = true
end
local function link(e)
  local opts = keys(e.opt,e.kind=="power" and powerkeys or signalkeys)
  local line = "\\EMR"..e.kind..opts.."{"..e.src.."}{"..e.dst.."}{"..e.label.."}"
  return line..(e.back and "{"..e.back.."}" or "")..";"
end

function M.render(settings,body)
  local g = parse(settings,body)
  layout(g)
  fit_legends(g)
  local lines = {"\\begin{emrpicture}"..g.settings}
  local previous
  if g.export then
    g.manual = {"% Editable EMR picture. Load emr.sty in the main document.",lines[1]}
  end
  local function add(section,line)
    lines[#lines+1] = line
    -- Keep the live drawing and editable snapshot on the same command stream.
    if g.manual then
      if previous~=section then
        g.manual[#g.manual+1] = "  % "..section
        previous = section
      end
      g.manual[#g.manual+1] = "  "..line
    end
  end
  for _,b in ipairs(g.list) do
    add("Elements", "\\EMR"..b.kind..keys(b.opt,blockkeys).." ("..b.name..") at ("..
      mm(b.x)..","..mm(b.y)..")"..(b.label and " {"..b.label.."}" or "")..";")
  end
  for _,e in ipairs(g.power) do
    power(g,e)
    add("Power pairs",link(e))
  end
  for name in pairs(g.sensors) do check(g.taps[name],"Unknown sensor: "..name) end
  for _,e in ipairs(g.power) do
    for _,key in ipairs({"tap","back tap"}) do
      local name = e.opt[key]
      if name then
        add("Sensors","\\EMRsensor"..keys(g.sensors[name] or {},words("rotate")).."{"..name.."};")
      end
    end
  end
  for _,e in ipairs(g.signal) do
    signal(g,e)
    add("Signals and references",link(e))
  end
  lines[#lines+1] = "\\end{emrpicture}"
  if g.manual then g.manual[#g.manual+1] = lines[#lines] end
  return table.concat(lines," "),g
end

local function export_picture(g)
  tex.sprint("\\csname emr@export\\endcsname{"..g.export.."}{")
  for _,line in ipairs(g.manual) do
    tex.sprint("\\csname emr@writeline\\endcsname{")
    -- Verbatim characters keep math, comments and user macros unexpanded.
    tex.sprint(-2,line)
    tex.sprint("}")
  end
  tex.sprint("}")
end

function M.draw(settings,body)
  local ok,result,g = pcall(M.render,settings,body)
  if ok then
    if g.export then export_picture(g) end
    tex.sprint(result)
  else
    tex.error("EMR layout: "..tostring(result),{"Check the declarations inside emrauto."})
  end
end
return M
