import json, hashlib, os
CATS = [
 ("Coupes",25,["Ford Mustang EcoBoost","BMW 430i","BMW M4","Audi A5","Audi RS 5","Mercedes-Benz C 300 Coupe","Mercedes-AMG C 63 Coupe","Lexus RC 350","Lexus LC 500","Toyota GR86","Subaru BRZ","Nissan Z","Porsche 718 Cayman","Jaguar F-Type","Infiniti Q60","Hyundai Veloster N","Kia Stinger","Bentley Continental GT","Aston Martin Vantage","Maserati GranTurismo","BMW 8 Series","Audi TT","Mercedes-Benz E-Class Coupe","Honda Civic Coupe","Hyundai Genesis Coupe"]),
 ("Muscle",22,["Dodge Challenger R/T","Dodge Challenger SRT Hellcat","Dodge Charger R/T","Dodge Charger SRT Hellcat","Ford Mustang GT","Ford Mustang Shelby GT500","Chevrolet Camaro SS","Chevrolet Camaro ZL1","Pontiac GTO","Plymouth Barracuda","Dodge Charger (1969)","Ford Torino GT","Chevrolet Chevelle SS","Pontiac Firebird Trans Am","Buick Grand National","Oldsmobile 442","Plymouth Road Runner","Ford Fairlane GT","Mercury Cougar XR-7","AMC Javelin","Dodge Challenger Demon","Ford Mustang Mach 1"]),
 ("Sports",20,["Porsche 911 Carrera","Porsche 911 Turbo S","Chevrolet Corvette Stingray","Chevrolet Corvette Z06","Nissan GT-R","Audi R8","Mercedes-AMG GT","BMW M8","Toyota GR Supra","Acura NSX","Lotus Emira","Alpine A110","Mazda MX-5 Miata","Fiat 124 Spider","BMW Z4","Porsche 718 Boxster","Ford GT","Dodge Viper","Lexus LFA","Jaguar XK"]),
 ("Super",18,["Lamborghini Huracan","Lamborghini Aventador","Ferrari 296 GTB","Ferrari F8 Tributo","Ferrari SF90 Stradale","McLaren 720S","McLaren 765LT","McLaren Artura","Porsche Taycan Turbo S","Rimac Nevera","Bugatti Chiron","Koenigsegg Jesko","Pagani Huayra","Lamborghini Revuelto","Ferrari Roma","Aston Martin DBS","Maserati MC20","Audi RS e-tron GT"]),
 ("SUVs",16,["Land Rover Range Rover","Land Rover Range Rover Sport","Porsche Cayenne","BMW X5","BMW X7","Mercedes-Benz GLE","Mercedes-Benz GLS","Audi Q7","Audi Q8","Tesla Model X","Tesla Model Y","Jeep Grand Cherokee","Ford Explorer","Toyota Land Cruiser","Cadillac Escalade","Lamborghini Urus"]),
 ("Sedans",14,["Toyota Camry","Honda Accord","Tesla Model 3","Tesla Model S","BMW 3 Series","BMW 5 Series","Mercedes-Benz C-Class","Mercedes-Benz E-Class","Audi A4","Audi A6","Hyundai Sonata","Kia K5","Nissan Altima","Lexus ES"]),
 ("Compacts",12,["Toyota Corolla","Honda Civic","Volkswagen Golf","Volkswagen Golf GTI","Mazda Mazda3","Hyundai Elantra","Kia Forte","Nissan Sentra","Subaru Impreza","Ford Focus","Mini Cooper","Fiat 500"]),
 ("Motorcycles",11,["Harley-Davidson Sportster","Harley-Davidson Fat Boy","Ducati Panigale V4","Yamaha YZF-R1","Kawasaki Ninja ZX-10R","Honda CBR1000RR","BMW S 1000 RR","Suzuki Hayabusa","Triumph Bonneville","Indian Scout","Vespa GTS"]),
 ("Off-Road",10,["Jeep Wrangler","Ford Bronco","Toyota 4Runner","Land Rover Defender","Mercedes-Benz G-Class","Ram 1500 TRX","Ford F-150 Raptor","Toyota Tacoma TRD Pro","Suzuki Jimny","Ineos Grenadier"]),
 ("Vans",9,["Ford Transit","Mercedes-Benz Sprinter","Volkswagen Transporter","Ram ProMaster","Chrysler Pacifica","Toyota Sienna","Honda Odyssey","Kia Carnival","Ford Transit Connect"]),
 ("Utility",7,["Ford F-150","Chevrolet Silverado","Ram 1500","Toyota Hilux","GMC Sierra","Jeep Gladiator","Boston Whaler 170 Montauk"]),
 ("Emergency",5,["Ford Police Interceptor Utility","Dodge Charger Pursuit","Chevrolet Tahoe PPV","Ford F-150 Responder","Ram 1500 SSV"]),
 ("Service",4,["Isuzu NPR Box Truck","Freightliner Cascadia","Kenworth T680","Peterbilt 579"]),
 ("Industrial",2,["Caterpillar 320 Excavator","John Deere 8R Tractor"]),
 ("Other",1,["Cessna 172 Skyhawk"]),
]
BRANDS=["Novara","Kestrel","Marlowe","Ondine","Caldera","Vireo","Halston","Sorrel","Tavira","Alder","Caspian","Rookwood","Vesper","Larkspur","Marisol","Ostra","Fenwick","Delmar","Isolde","Corvina","Brixton","Sable","Tempest","Aurelia"]
MODELS=["Arcline","Borealis","Cinder","Dune","Ember","Fable","Gale","Harbor","Ion","Juniper","Kite","Lagoon","Mistral","Nocturne","Onyx","Palma","Quarry","Ridge","Solace","Tide","Umbra","Vale","Wisp","Zephyr","Alto","Brisa","Cove","Drift","Echo","Flint","Garnet","Haven","Iris","Jetty","Karma","Lumen","Mirage","Nimbus","Opal","Pier","Rune","Sirocco","Talon","Ultra","Vela","Wave","Xenon","Yield","Zinc","Arc","Bolt","Cliff","Dawn","Edge","Flux","Glow","Haze","Inlet","Jolt","Keel","Loop","Marsh","North","Orbit","Peak","Reef","Shore","Trail","Urban","Vivid","West","Yard","Zenith","Atlas","Beacon","Canyon","Delta","Estuary","Fjord","Grotto","Hollow","Isle","Jade","Knoll","Ledge","Mesa","Notch","Oasis","Plume","Quill","Raven","Summit","Terra","Union","Vault","Willow","Xylem","Yonder","Zonal","Amber","Basin","Cobalt","Dorado","Elm","Falcon","Granite","Herald","Indigo","Jasper","Kelp","Lotus","Magma","Nectar","Obsidian","Pumice","Quartz","Rowan","Saffron","Topaz","Ursa","Verdant","Walnut","Xeric","Yucca","Zircon"]
# category: (kg range, hp, Nm, 0-100, top, seats, value range, years)
SPEC={
 "Coupes":((1300,1900),(200,600),(300,750),(3.5,6.5),(230,320),4,(28000,220000),(2015,2025)),
 "Muscle":((1600,2100),(350,840),(500,1050),(3.2,5.8),(240,330),4,(35000,120000),(1968,2024)),
 "Sports":((1100,1750),(180,660),(240,800),(2.8,6.0),(230,340),2,(30000,260000),(2014,2025)),
 "Super":((1250,2300),(550,1900),(650,2300),(1.9,3.4),(300,440),2,(220000,3200000),(2015,2025)),
 "SUVs":((1700,2700),(240,650),(350,900),(3.8,7.5),(200,305),5,(38000,260000),(2016,2025)),
 "Sedans":((1350,2100),(170,510),(240,650),(3.1,8.0),(200,290),5,(24000,110000),(2016,2025)),
 "Compacts":((1050,1450),(110,320),(160,420),(4.7,10.0),(170,270),5,(18000,48000),(2016,2025)),
 "Motorcycles":((150,360),(12,215),(12,180),(2.6,9.0),(95,300),2,(4500,32000),(2015,2025)),
 "Off-Road":((1100,2900),(100,702),(130,880),(3.7,12.0),(140,190),5,(28000,150000),(2016,2025)),
 "Vans":((1600,2800),(130,330),(280,510),(6.5,12.0),(150,200),7,(28000,75000),(2016,2025)),
 "Utility":((700,2600),(90,430),(120,650),(5.5,11.0),(60,180),5,(26000,85000),(2016,2025)),
 "Emergency":((1900,2700),(280,400),(400,600),(5.5,7.5),(180,240),5,(45000,80000),(2018,2025)),
 "Service":((4500,9000),(210,510),(800,2500),(12.0,20.0),(110,140),2,(65000,190000),(2016,2025)),
 "Industrial":((8000,22000),(130,410),(600,1800),(15.0,30.0),(25,50),1,(120000,380000),(2016,2025)),
 "Other":((750,760),(160,180),(300,340),(8.0,10.0),(220,240),4,(280000,450000),(2015,2025)),
}
def h(s): return int(hashlib.md5(s.encode()).hexdigest()[:8],16)
def between(seed,lo,hi,dec=0):
    v=lo+(seed%1000)/999*(hi-lo)
    return round(v,dec) if dec else int(round(v))
entries=[]; used=set(); mi=0
for cat,count,reals in CATS:
    assert len(reals)==count,(cat,len(reals))
    for i,real in enumerate(reals):
        while True:
            name=f"{BRANDS[(h(real)+i)%len(BRANDS)]} {MODELS[mi%len(MODELS)]}"; mi+=1
            if name not in used: used.add(name); break
        s=SPEC[cat]; seed=h(real+cat)
        frac=(i+0.5)/count
        def interp(rng,shift,dec=0,log=False):
            import math
            j=((seed>>shift)%21-10)/100.0
            f=min(1,max(0,frac+j))
            v=math.exp(math.log(rng[0])+(math.log(rng[1])-math.log(rng[0]))*f) if log else rng[0]+(rng[1]-rng[0])*f
            return round(v,dec) if dec else int(round(v))
        entries.append(dict(id=f"vice-{len(entries)+1:03d}",fictional=name,real=real,category=cat,
          yearFrom=s[7][0],yearTo=s[7][1],weightKg=interp(s[0],1),powerHp=interp(s[1],3),
          torqueNm=interp(s[2],5),zeroTo100=round(s[3][1]+(s[3][0]-s[3][1])*min(1,max(0,frac+((seed>>7)%21-10)/100)),1),
          topSpeedKmh=interp(s[4],9),seats=s[5],valueUSD=int(round(interp(s[6],11,log=True)/100)*100)))
assert len(entries)==176
root=os.path.expanduser("~/workspace/grand-vault")
# Swift file
lines=["import Foundation","","// GENERATED by tools/generate_vice_catalog.py — original fictional Vice names",
"// mapped to real-world equivalents. 176 entries across 15 categories.","",
"struct ViceVehicle: Identifiable, Codable, Hashable {",
"    let id: String","    let fictionalName: String","    let realName: String","    let category: String",
"    let yearFrom: Int","    let yearTo: Int","    let weightKg: Int","    let powerHp: Int",
"    let torqueNm: Int","    let zeroTo100: Double","    let topSpeedKmh: Int","    let seats: Int","    let valueUSD: Int","}","",
"enum ViceCatalog {",
'    static let categories: [(name: String, count: Int)] = [']
for cat,count,_ in CATS: lines.append(f'        ("{cat}", {count}),')
lines+=["    ]","","    static let all: [ViceVehicle] = ["]
for e in entries:
    lines.append(f'        ViceVehicle(id: "{e["id"]}", fictionalName: "{e["fictional"]}", realName: "{e["real"]}", category: "{e["category"]}", yearFrom: {e["yearFrom"]}, yearTo: {e["yearTo"]}, weightKg: {e["weightKg"]}, powerHp: {e["powerHp"]}, torqueNm: {e["torqueNm"]}, zeroTo100: {e["zeroTo100"]}, topSpeedKmh: {e["topSpeedKmh"]}, seats: {e["seats"]}, valueUSD: {e["valueUSD"]}),')
lines+=["    ]","}",""]
open(f"{root}/GrandVault/ViceCatalog.swift","w").write("\n".join(lines))
json.dump(entries,open("/tmp/vice.json","w"),indent=1)
print("ok",len(entries), "sample", entries[0], entries[-1])
