--!strict
-- Shop: what the shop sells and for how much (docs/SHOP_PLAN.md).
--
-- Packs cost biscuits or Robux, and biscuits can be earned or bought. That makes the packs "paid
-- random items" on Roblox: the exact odds are shown before buying (ShopScreen), and players who may
-- not buy such items (player attribute PaidRandom isn't true, set by ShopServer) can't spend Robux
-- on packs or biscuits. Their packs cost biscuits they earned.
--
-- Buying biscuits and then packs has to stay a little cheaper than packs for Robux: checked below.
--
-- product: the developer product on Roblox; 0 = not made yet, so it can't be bought.
-- robux: its price there, shown until Roblox tells the real one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Items)
local Packs = require(ReplicatedStorage.Packs)

local Shop = {}

export type Offer = { count: number, price: number, robux: number, product: number } -- price: in biscuits
Shop.Packs = {
	{ id = "Regular", line = "One random item", offers = {
		{ count = 1, price = 300, robux = 79, product = 3751847461 },
		{ count = 5, price = 1350, robux = 349, product = 3751847611 },
	} },
	{ id = "Gold", line = "One item, Rare or better", offers = {
		{ count = 1, price = 750, robux = 199, product = 3751847613 },
		{ count = 5, price = 3375, robux = 879, product = 3751847621 },
	} },
} :: { { id: string, line: string, offers: { Offer } } }

Shop.Biscuits = {
	{ amount = 400, robux = 99, product = 3751847623 },
	{ amount = 1000, robux = 239, product = 3751847628 },
	{ amount = 2250, robux = 519, product = 3751847631 },
	{ amount = 4500, robux = 999, product = 3751847636 },
} :: { { amount: number, robux: number, product: number } }

-- item: an Items key. Uncommon 99, Rare 179, Epic 299, Legendary 499.
export type Featured = { item: string, robux: number, product: number }
Shop.Featured = {
	{ item = "stick_northern_lights", robux = 499, product = 3751847637 },
	{ item = "stick_icicle", robux = 299, product = 3751847640 },
	{ item = "tape_knit", robux = 99, product = 3751847644 },
} :: { Featured }

-- Paid for a featured item they have already (a pack held it meanwhile): biscuits for each Robux
-- of its price.
local INSTEAD = 4

-- What a product gives: one of item (or `instead` biscuits if they have it), pack or biscuits.
export type Sold = { item: string?, instead: number?, pack: string?, count: number?, biscuits: number? }
local byProduct: { [number]: Sold } = {}
local function sell(product: number, sold: Sold)
	if product ~= 0 then
		assert(not byProduct[product], "one product sold twice: " .. product)
		byProduct[product] = sold
	end
end

local dearest = 0 -- Robux for a biscuit, in the worst bundle
for _, b in Shop.Biscuits do
	dearest = math.max(dearest, b.robux / b.amount)
	sell(b.product, { biscuits = b.amount })
end
for _, p in Shop.Packs do
	assert(Packs.find(p.id), "no such pack in the shop: " .. p.id)
	for _, o in p.offers do
		assert(o.price * dearest < o.robux, p.id .. " is cheaper for Robux than with bought biscuits")
		sell(o.product, { pack = p.id, count = o.count })
	end
end
for _, f in Shop.Featured do
	assert(Items.find(f.item), "no such item in the shop: " .. f.item)
	sell(f.product, { item = f.item, instead = f.robux * INSTEAD })
end

-- The price of this many packs in biscuits; nil if that isn't for sale.
function Shop.price(pack: any, count: any): number?
	for _, p in Shop.Packs do
		for _, o in p.offers do
			if p.id == pack and o.count == count then
				return o.price
			end
		end
	end
	return nil
end

function Shop.find(product: any): Sold?
	return if typeof(product) == "number" then byProduct[product] else nil
end

return Shop
