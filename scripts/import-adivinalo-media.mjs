import {mkdirSync,existsSync,copyFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
// Pass the extracted original ZIP directory, not the ZIP itself.
const source=process.argv[2];
if(!source)throw new Error('Uso: node scripts/import-adivinalo-media.mjs <carpeta extraída>');
const counts={tv:12,movil:12,categorias:8,insignias:9};
for(const [dir,count] of Object.entries(counts)){
 const files=readdirSync(join(source,dir)).filter(f=>f.endsWith('.png'));
 if(files.length!==count)throw new Error(dir+': se esperaban '+count+' PNG');
}
for(const dir of Object.keys(counts)){
 const dest=join('public','media','adivinalo',dir);mkdirSync(dest,{recursive:true});
 for(const file of readdirSync(join(source,dir)).filter(f=>f.endsWith('.png')))copyFileSync(join(source,dir,file),join(dest,file));
}
console.log('41 PNG originales importados.');
