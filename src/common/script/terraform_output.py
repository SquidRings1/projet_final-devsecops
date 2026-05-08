import json
import yaml

def represent_none(self, _):
    return self.represent_scalar('tag:yaml.org,2002:null', '')

yaml.add_representer(type(None), represent_none)

with open('terraform.tfstate', 'r') as file:
    data = file.read()
    
data = json.loads(data)

public_ip = data['outputs']['public_ip']['value']
print(f"Public IP: {public_ip}")

with open('ansible/inventory/host.yml', 'r') as inventory_file:
    inventory = yaml.safe_load(inventory_file)

inventory['all']['children']['ec2']['hosts'] = {public_ip: None}

with open('ansible/inventory/host.yml', 'w') as inventory_file:
    yaml.dump(inventory, inventory_file, default_flow_style=False)