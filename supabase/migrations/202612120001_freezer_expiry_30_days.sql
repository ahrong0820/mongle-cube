-- Household freezer management period: exact 30 x 24 hours.
-- Keep the original recipe lookup and all other trigger behavior.
create or replace function private.set_cube_batch_values()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare v_recipe_id uuid;
begin
  if new.recipe_id is null and private.is_household_member(new.household_id) then
    select recipe.id into v_recipe_id from public.cube_recipes as recipe
    where recipe.household_id=new.household_id and recipe.archived_at is null
      and pg_catalog.lower(pg_catalog.btrim(recipe.name))=pg_catalog.lower(pg_catalog.btrim(new.name))
    order by recipe.updated_at desc,recipe.id desc limit 1;
    if v_recipe_id is null then
      begin
        insert into public.cube_recipes(household_id,name,category,default_unit_amount,default_unit)
        values(new.household_id,pg_catalog.btrim(new.name),new.category,new.unit_amount,new.unit) returning id into v_recipe_id;
      exception when unique_violation then
        select recipe.id into v_recipe_id from public.cube_recipes as recipe
        where recipe.household_id=new.household_id and recipe.archived_at is null
          and pg_catalog.lower(pg_catalog.btrim(recipe.name))=pg_catalog.lower(pg_catalog.btrim(new.name)) limit 1;
      end;
    end if;
    new.recipe_id:=v_recipe_id;
  end if;
  if tg_op = 'INSERT' then
    new.expires_at := new.prepared_at + interval '720 hours';
  elsif new.prepared_at is distinct from old.prepared_at then
    new.expires_at := new.prepared_at + interval '720 hours';
  elsif new.deleted_at is null and new.quantity > 0
    and old.expires_at > pg_catalog.now()
    and old.expires_at = old.prepared_at + interval '336 hours' then
    new.expires_at := new.prepared_at + interval '720 hours';
  else
    -- Preserve expired and historical batches on unrelated updates.
    new.expires_at := old.expires_at;
  end if;
  new.updated_at:=pg_catalog.now();
  return new;
end;
$function$;

-- Only existing, non-expired, physically remaining stock still using the
-- old 14-day policy. Never resurrect expired, deleted, or empty batches.
update public.cube_batches
set expires_at = prepared_at + interval '720 hours'
where deleted_at is null
  and quantity > 0
  and expires_at > pg_catalog.now()
  and expires_at = prepared_at + interval '336 hours';
