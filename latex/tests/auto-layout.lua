-- Exercise the loaded module in the same interpreter as the drawings.
local render = assert(emrLayout.render)
local count = 0
local function expect(condition, message)
  assert(condition, message)
  count = count+1
end

local chain = [[
  \EMRsource (dc) {DC};
  \EMRconversion (ch) {Chopper};
  \EMRaccumulation (L);
  \EMRpower[tap=u]{dc}{ch}{$u$}{$i$};
  \EMRpower[back tap=i]{ch}{L}{$v$}{$i_L$};
  \EMRstrategy (ems) [under=ci];
  \EMRcontroller (ci) [inverse of=L];
  \EMRinversion (inv) [inverse of=ch];
  \EMRsignal{ci-left}{inv-right}{$u_{h,\mathrm{ref}}$};
  \EMRsignal{u}{inv-left}{$u$};
  \EMRsignal{i}{ci-right}{$i_L$};
]]
local output,g = render("spacing=large",chain)
local b = g.names
expect(b.dc.x==0 and b.ch.x==33 and b.L.x==60,"Buck converter columns")
expect(b.ci.x==60 and b.ci.y==-27 and b.ems.y==-54,"Control rows")
expect(output:find([[\EMRsensor{i}]],1,true) and output:find([[\EMRsensor{u}]],1,true),
       "Sensors on both paths")
expect(output==render("spacing=large",chain),"Deterministic and isolated pictures")
expect(output:find([[$u_{h,\mathrm{ref}}$]],1,true),"Nested label groups")

local _,p = render("a=9mm,gap=26mm,branch gap=15mm",[[
  \EMRsource (dc);
  \EMRcoupling (bus);
  \EMRconversion (b);
  \EMRconversion (a);
  \EMRpower{dc}{bus}{}{};
  \EMRpower{bus-2}{b}{}{};
  \EMRpower{bus-1}{a}{}{};
]])
expect(p.names.bus.y==-3 and p.names.a.y==12 and p.names.b.y==-12,"Branch order")
expect(p.power[2].opt.fan=="true" and p.power[3].opt.fan=="true","Automatic fan")

local _,m = render("gap=21mm",[[
  \EMRsource[width=22mm] (bat) at (0,0);
  \EMRtransducer (drive);
  \EMRconversion (gear) [xshift=4mm];
  \EMRpower{bat}{drive}{}{};
  \EMRpower{drive}{gear}{}{};
  \EMRinversion (inv) [inverse of=gear,xshift=-2mm];
  \EMRcontroller (other) [under=gear];
]])
expect(m.names.drive.x==36 and m.names.gear.x==69 and m.names.inv.x==67,"Manual offsets")
expect(m.names.other.y<m.names.inv.y,"Shared control column")

local buck = [[
  \EMRsource (dc);
  \EMRaccumulation (C) {Capacitor};
  \EMRsource (load);
  \EMRpower{dc}{C}{}{};
  \EMRpower{C}{load}{}{};
  \EMRcontroller (cv) [inverse of=C];
  \EMRstrategy (ems) [under=cv] {Strategy};
  \EMRcriterion{ems-right}{cv-right}{$u_{C,\mathrm{ref}}$};
]]
for name,values in pairs({small={12,8,12}, medium={16,13,14}, large={21,19,16}}) do
  local _,pic = render("spacing="..name,buck)
  local n,e = pic.names,pic.signal[1]
  expect(n.C.x==10+values[1] and n.ems.y==-2*(8+values[2]) and pic.lane==values[3],name)
  expect(e.opt.via:find(string.format("(%gmm,",n.load.x),1,true) and
         e.opt.label=="below" and e.opt.pos==".75","Outside bend at load column")
end
expect(render("",buck)==render("spacing=small",buck),"Compact default")
local _,override = render("spacing=large,gap=17mm,row gap=9mm",buck)
expect(override.names.C.x==27 and override.names.ems.y==-34,"Explicit gaps take priority")
local top = buck:gsub("ems%-right","ems-top")
local _,bent = render("",top)
expect(bent.signal[1].opt.via:find("++(0mm,4mm)",1,true),"Top to side")
local _,shifted = render("",top:gsub("under=cv","under=load"))
expect(shifted.names.ems.y<shifted.names.cv.y and shifted.signal[1].opt.via=="|-","Separate strategy row")
local _,direct = render("",top:gsub("cv%-right","cv-bottom"))
expect(not direct.signal[1].opt.via,"Straight criterion")
expect(not pcall(render,"spacing=invalid",buck),"Unknown spacing")

local function reject(body,reason)
  local ok,err = pcall(render,"",body)
  expect(not ok and tostring(err):find(reason,1,true),"Expected error: "..reason)
end
reject(chain..[[\EMRsource (dc);]],"Duplicate block")
reject(chain..[[\EMRpower{L}{dc}{}{};]],"Power cycle")
reject(chain..[[\EMRpower{ch}{missing}{}{};]],"Unknown element")
reject(chain..[[\EMRpower{ch-2}{L}{}{};]],"Invalid branch")
reject(chain..[[\EMRsignal{i}{ci-wrong}{};]],"Invalid port")
reject(chain..[[\EMRstrategy (s) [under=s];]],"Circular alignment")
reject(chain..[[\EMRcontroller (q) at (0,0);]],"Overlapping blocks")
reject(chain..[[\EMRsource (q) at (-2,0); \EMRpower{L}{q}{}{};]],"horizontal space")
reject(chain..[[\EMRpower[tap=u]{dc}{L}{}{};]],"Duplicate tap")
reject([[\EMRsource (dc)]],"Expected ;")
-- A relative override changes one placement, leaving power columns automatic.
local inline = buck:gsub("under=cv","right=of cv"):gsub("ems%-right","ems-left")
for name,gap in pairs({small=12,medium=16,large=21}) do
  local _,pic = render("spacing="..name,inline)
  local cv,ems = pic.names.cv,pic.names.ems
  expect(ems.y==cv.y and ems.x==cv.x+(cv.w+ems.w)/2+gap,"Relative gap "..name)
  expect(not pic.signal[1].opt.via and pic.signal[1].src=="ems-left","Straight side reference")
end
local _,side = render("export=Inline",inline:gsub("right=of cv","right=9mm of cv,width=18mm"))
expect(side.names.ems.x==side.names.load.x and side.names.ems.y==-16,"Exact edge clearance")
expect(table.concat(side.manual,"\n"):find("(ems) at (44mm,-16mm)",1,true),"Export fixed coordinates")
local _,relative = render("gap=15mm,row gap=7mm",[[
  \EMRstrategy (ems) [right=of cv,xshift=1mm,yshift=-2mm];
  \EMRcontroller[width=12mm,height=10mm] (cv) [below=of plant,xshift=3mm];
  \EMRsource (plant) at (2,1);
  \EMRconversion[scale=1.5] (before) [left=1cm of plant];
  \EMRinversion (upper) [above=2mm of before];
  \EMRstrategy (lower) [under=cv];
]])
local n = relative.names
expect(n.cv.x==23 and n.cv.y==-6,"Below a fixed element with an offset")
expect(n.ems.x==57 and n.ems.y==-8,"Forward references and two offsets")
expect(n.before.x==-4 and n.before.y==10,"Left of a resized element")
expect(n.upper.x==-4 and n.upper.y==22,"Above a relative element")
expect(n.lower.y==-22,"Row below a relatively placed control")
local _,mixed = render("",[[
  \EMRsource (src);
  \EMRconversion (ch) [right=20mm of src];
  \EMRaccumulation (L);
  \EMRpower{src}{ch}{}{};
  \EMRpower{ch}{L}{}{};
]])
expect(mixed.names.ch.x==32 and mixed.names.L.x==50,"Next automatic column follows a shifted element")
reject([[\EMRsource (a) [right=of unknown];]],"Unknown alignment target")
reject([[\EMRsource (a) [right=of b]; \EMRsource (b) [left=of a];]],"Circular alignment")
reject([[\EMRsource (a) [left=of b,above=of c];]],"Conflicting placement")
reject([[\EMRcontroller (a) [under=b,right=of b];]],"Conflicting placement")
reject([[\EMRcontroller (a) at (0,0) [right=of b];]],"Conflicting placement")
reject([[\EMRsource (a) [right=9mm];]],"Expected right")
reject([[\EMRsource (a); \EMRcontroller (c) [right=of a,xshift=-13mm];]],"Overlapping blocks")
local live,snapshot = render("spacing=large,export=Drive-1",chain)
expect(live==output and not g.manual and not g.export,"Export is optional and leaves rendering unchanged")
expect(snapshot.export=="Drive-1.tex","Default extension")
local _,explicit = render("export=Drive_2.tex",chain)
expect(explicit.export=="Drive_2.tex","Explicit extension")
local code = table.concat(snapshot.manual,"\n")
expect(code:find([[\begin{emrpicture}]],1,true) and code:find([[\end{emrpicture}]],1,true)
       and not code:find("emrauto",1,true),"Manual fragment")
expect(code:find("(ci) at (60mm,-27mm)",1,true) and code:find([[$u_{h,\mathrm{ref}}$]],1,true),
       "Coordinates and labels survive export")
for _,bad in ipairs({"export","export=../file","export=dir/file","export=foo.lua","export=.hidden"}) do
  expect(not pcall(render,bad,chain),"Reject invalid file option "..bad)
end
texio.write_nl("term and log","EMR automatic layout checks passed: "..count)
